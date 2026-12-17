#!/usr/bin/env bash
# Observability Bootcamp — complete reproducible single-VM setup.
# IMPORTANT: only run this lab on a private native Linux Docker host.
# Default: prepare files and prerequisites; no application containers started.
set -Eeuo pipefail
umask 022

BASE_DIR=/opt
FILES_ONLY=0
ADD_KUMA=0
INSTALL_DOCKER=0
PULL=0
START=0
TEST=0

say() { printf '\n[setup] %s\n' "$*"; }
die() { printf '\n[setup] ERROR: %s\n' "$*" >&2; exit 1; }
usage() {
  cat <<'HELP'
Usage: sudo bash setup-observability-lab.sh [options]

Default: generate all lab files under /opt, check the Linux Docker host,
configure vm.max_map_count if needed, create the shared Docker network and
validate all Compose files. Does not pull images or start containers.

  --install-docker    Install Docker Engine/Compose if missing (Ubuntu only;
                      requires access to the official Docker apt repository).
  --pull              Pull tool/base images and build the demo app images.
  --start             Start all services in dependency order.
  --test              Smoke-test the running metrics, log and tracing pipelines.
  --files-only        Generate files without Docker, apt, sysctl or network changes.
  --add-kuma          Upgrade an existing lab with only Kuma's Compose file;
                      preserve existing helper and guide.
                      Preserve customized files. No services started.
  --base-dir PATH     Override /opt (e.g. --files-only --base-dir /tmp/lab-preview).
  -h, --help          Show this help.

No customized files are overwritten; no containers, Docker networks,
or volumes are removed. Docker daemon settings and mirrors are not changed.
Elasticsearch security is disabled for this private, synthetic-data lab.
Published web endpoints bind to all IPv4 interfaces; SMTP is loopback-only; use only an isolated trusted
lab network. Never expose or forward these ports to the Internet.
HELP
}
while (($#)); do
  case "$1" in
    --install-docker) INSTALL_DOCKER=1 ;;
    --pull) PULL=1 ;;
    --start) START=1 ;;
    --test) TEST=1 ;;
    --files-only) FILES_ONLY=1 ;;
    --add-kuma) ADD_KUMA=1 ;;
    --base-dir)
      (($# >= 2)) || die '--base-dir requires an absolute path.'
      BASE_DIR=$2; shift ;;
    -h|--help) usage; exit 0 ;;
    *) die "Unknown option: $1" ;;
  esac
  shift
done
[[ "$BASE_DIR" == /* && "$BASE_DIR" != / ]] || die 'Base directory must be an absolute path other than /.'
[[ "$BASE_DIR" != *$'\n'* && "$BASE_DIR" != *:* ]] || die 'Base path must not contain a colon or newline (Docker bind mounts).'
BASE_DIR="$(realpath -m -- "$BASE_DIR")"
[[ "$BASE_DIR" != / ]] || die 'Base directory cannot be /.'
if (( ADD_KUMA )); then
  (( !(INSTALL_DOCKER || PULL || START || TEST) )) ||
    die '--add-kuma only generates/updates files; start Kuma separately.'
  FILES_ONLY=1
fi
if (( FILES_ONLY && (INSTALL_DOCKER || PULL || START || TEST) )); then
  die '--files-only cannot be combined with --install-docker, --pull, --start or --test.'
fi
if (( ! FILES_ONLY )); then
  [[ "$(uname -s)" == Linux ]] || die 'This setup requires a native Linux Docker host.'
  (( EUID == 0 )) || die 'Run with sudo: sudo bash setup-observability-lab.sh'
fi
# All generated files are staged first, so existing conflicting files can be
# detected before touching those directories or changing system settings.
STAGE="$(mktemp -d)"
trap 'rm -rf -- "$STAGE"' EXIT
trap 'printf "\n[setup] Failed at line %s. No existing data was deleted.\n" "$LINENO" >&2' ERR

mkdir -p -- "$STAGE/apm-demo"
cat > "$STAGE/apm-demo/.dockerignore" <<'OBSERVABILITY_FILE_1_END'
__pycache__/
*.pyc
OBSERVABILITY_FILE_1_END

mkdir -p -- "$STAGE/apm-demo"
cat > "$STAGE/apm-demo/Dockerfile" <<'OBSERVABILITY_FILE_2_END'
FROM python:3.12-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app.py .
ENV ELASTIC_APM_SERVER_URL=http://apm-server:8200 \
    ELASTIC_APM_ENVIRONMENT=lab \
    ELASTIC_APM_TRANSACTION_SAMPLE_RATE=1.0 \
    ELASTIC_APM_CENTRAL_CONFIG=false \
    ELASTIC_APM_CAPTURE_BODY=off \
    ELASTIC_APM_CAPTURE_HEADERS=false
CMD ["python", "-u", "app.py"]
OBSERVABILITY_FILE_2_END

mkdir -p -- "$STAGE/apm-demo"
cat > "$STAGE/apm-demo/app.py" <<'OBSERVABILITY_FILE_3_END'
"""Two-service APM teaching app (synthetic data; not a production server)."""
import json
import os
import time
import threading
from datetime import datetime, timezone

import elasticapm
import requests
from flask import Flask, jsonify
from elasticapm.contrib.flask import ElasticAPM

app = Flask(__name__)
apm = ElasticAPM(app)
role = os.environ.get("SERVICE_ROLE", "order")
service = os.environ.get("ELASTIC_APM_SERVICE_NAME", f"{role}-api")
logfile = f"/logs/{service}.ndjson"
log_lock = threading.Lock()


def log_event(level, message, status=None):
    event = {
        "event_time": datetime.now(timezone.utc).isoformat(timespec="milliseconds"),
        "log": {"level": level},
        "service": {"name": service},
        "message": message,
    }
    trace_id = elasticapm.get_trace_id()
    txn_id = elasticapm.get_transaction_id()
    if trace_id:
        event["trace"] = {"id": trace_id}
    if txn_id:
        event["transaction"] = {"id": txn_id}
    if status is not None:
        event["http"] = {"response": {"status_code": status}}
    line = json.dumps(event)
    with log_lock:
        print(line, flush=True)
        with open(logfile, "a", encoding="utf-8") as f:
            f.write(line + "\n")


@app.get("/health")
def health():
    return jsonify(status="ok", service=service), 200


@app.get("/pay/<mode>")
def pay(mode):
    if role != "payment" or mode not in ("normal", "slow", "fail"):
        return jsonify(error="not found"), 404

    log_event("info", f"Payment requested: {mode}")
    with elasticapm.capture_span("simulate payment"):
        time.sleep(1.9 if mode == "slow" else 0.05)
    if mode == "fail":
        log_event("error", "Simulated payment failure", 500)
        raise RuntimeError("Simulated payment failure")
    log_event("info", "Payment completed", 200)
    return jsonify(payment="ok"), 200


@app.get("/order/<mode>")
def order(mode):
    if role != "order" or mode not in ("normal", "slow", "fail"):
        return jsonify(error="not found"), 404

    log_event("info", f"Order requested: {mode}")
    time.sleep(0.1)
    trace_id = elasticapm.get_trace_id()
    try:
        result = requests.get(f"http://payment-api:8080/pay/{mode}", timeout=5)
        if result.status_code >= 500:
            log_event("error", "Payment returned server error", 502)
            return jsonify(order="failed", trace_id=trace_id), 502
        log_event("info", "Order completed", 200)
        return jsonify(order="ok", trace_id=trace_id), 200
    except requests.RequestException:
        log_event("error", "Payment unavailable", 502)
        return jsonify(order="failed", trace_id=trace_id), 502


if __name__ == "__main__":
    os.makedirs("/logs", exist_ok=True)
    app.run(host="0.0.0.0", port=8080, debug=False, threaded=True)
OBSERVABILITY_FILE_3_END

mkdir -p -- "$STAGE/apm-demo"
cat > "$STAGE/apm-demo/compose.yaml" <<'OBSERVABILITY_FILE_4_END'
services:
  order-api:
    build: .
    container_name: order-api
    restart: unless-stopped
    environment:
      SERVICE_ROLE: order
      ELASTIC_APM_SERVICE_NAME: order-api
    ports:
      - "0.0.0.0:8081:8080"
    volumes:
      - ../observability-logs:/logs

  payment-api:
    build: .
    container_name: payment-api
    restart: unless-stopped
    environment:
      SERVICE_ROLE: payment
      ELASTIC_APM_SERVICE_NAME: payment-api
    volumes:
      - ../observability-logs:/logs

networks:
  default:
    name: observability
    external: true
OBSERVABILITY_FILE_4_END

mkdir -p -- "$STAGE/apm-demo"
cat > "$STAGE/apm-demo/requirements.txt" <<'OBSERVABILITY_FILE_5_END'
Flask==3.0.3
requests==2.32.5
elastic-apm[flask]==6.26.3
OBSERVABILITY_FILE_5_END

mkdir -p -- "$STAGE/apm-server"
cat > "$STAGE/apm-server/compose.yaml" <<'OBSERVABILITY_FILE_7_END'
services:
  apm-server:
    image: docker.elastic.co/apm/apm-server:9.6.0
    container_name: apm-server
    restart: unless-stopped
    command:
      - -e
      - -E
      - apm-server.host=0.0.0.0:8200
      - -E
      - 'output.elasticsearch.hosts=["http://elasticsearch:9200"]'
    ports:
      - "0.0.0.0:8200:8200"

networks:
  default:
    name: observability
    external: true
OBSERVABILITY_FILE_7_END

mkdir -p -- "$STAGE/checkout-logging"
cat > "$STAGE/checkout-logging/.dockerignore" <<'OBSERVABILITY_FILE_9_END'
logs/
__pycache__/
*.pyc
OBSERVABILITY_FILE_9_END

mkdir -p -- "$STAGE/checkout-logging"
cat > "$STAGE/checkout-logging/Dockerfile" <<'OBSERVABILITY_FILE_10_END'
FROM python:3.12-alpine
WORKDIR /app
COPY app.py .
CMD ["python", "-u", "app.py"]
OBSERVABILITY_FILE_10_END

mkdir -p -- "$STAGE/checkout-logging"
cat > "$STAGE/checkout-logging/app.py" <<'OBSERVABILITY_FILE_11_END'
"""Small teaching app: metrics + NDJSON logs. Not production server code."""
import os
import json
import time
import threading
from collections import Counter
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from uuid import uuid4

PORT = int(os.getenv("APP_PORT", "8080"))
LOG_DIR = os.getenv("LOG_DIR", "/logs")
CAPACITY = 4
BUCKETS = (0.1, 0.25, 0.5, 1, 2.5, 5)
CODES = (200, 404, 503)
lock = threading.Lock()
log_lock = threading.Lock()
slots = threading.BoundedSemaphore(CAPACITY)
counts = Counter({status: 0 for status in CODES})
bucket = Counter({limit: 0 for limit in BUCKETS})
observations = 0
duration_sum = 0.0
busy = 0
queued = 0

def emit(path, rid, level, action, msg, code=None):
    event = {
        "event_time": datetime.now(timezone.utc).isoformat(timespec="milliseconds"),
        "service": {"name": "checkout-demo"},
        "log": {"level": level},
        "event": {"action": action},
        "url": {"path": path},
        "http": {"request": {"id": rid}},
        "message": msg,
    }
    if code is not None:
        event["http"]["response"] = {"status_code": code}
    line = json.dumps(event)
    with log_lock:
        print(line, flush=True)
        if LOG_DIR:
            with open(os.path.join(LOG_DIR, "demo.ndjson"), "a", encoding="utf-8") as file:
                file.write(line + "\n")

def metrics():
    with lock:
        lines = [
            "# HELP checkout_requests_total Completed checkout requests by status.",
            "# TYPE checkout_requests_total counter",
        ]
        lines += [f'checkout_requests_total{{status="{code}"}} {counts[code]}' for code in CODES]
        lines += [
            "# HELP checkout_request_duration_seconds End-to-end request duration.",
            "# TYPE checkout_request_duration_seconds histogram",
        ]
        lines += [f'checkout_request_duration_seconds_bucket{{le="{limit}"}} {bucket[limit]}' for limit in BUCKETS]
        lines += [
            f'checkout_request_duration_seconds_bucket{{le="+Inf"}} {observations}',
            f"checkout_request_duration_seconds_sum {duration_sum}",
            f"checkout_request_duration_seconds_count {observations}",
            "# HELP checkout_workers_busy Occupied checkout worker slots.",
            "# TYPE checkout_workers_busy gauge",
            f"checkout_workers_busy {busy}",
            "# HELP checkout_worker_capacity Maximum checkout worker slots.",
            "# TYPE checkout_worker_capacity gauge",
            f"checkout_worker_capacity {CAPACITY}",
            "# HELP checkout_queue_waiting Requests waiting for a worker slot.",
            "# TYPE checkout_queue_waiting gauge",
            f"checkout_queue_waiting {queued}",
        ]
        return ("\n".join(lines) + "\n").encode()

class Handler(BaseHTTPRequestHandler):
    def reply(self, code, payload, rid=None, content="text/plain"):
        self.send_response(code)
        self.send_header("Content-Type", content)
        self.send_header("Content-Length", str(len(payload)))
        if rid:
            self.send_header("X-Request-ID", rid)
        self.end_headers()
        self.wfile.write(payload)

    def do_GET(self):
        global busy, queued, observations, duration_sum
        path = self.path.split("?", 1)[0]
        if path == "/metrics":
            return self.reply(200, metrics(), content="text/plain; version=0.0.4; charset=utf-8")

        rid = uuid4().hex[:12]
        emit(path, rid, "info", "request_received", "Request received")
        if path == "/health":
            emit(path, rid, "info", "request_completed", "Request completed", 200)
            return self.reply(200, f"200 request_id={rid}\n".encode(), rid)

        began = time.monotonic()
        with lock:
            queued += 1
        slots.acquire()
        with lock:
            queued -= 1
            busy += 1
        code = 404
        try:
            if path == "/checkout/slow":
                time.sleep(2)
                code = 200
            elif path == "/checkout/fail":
                time.sleep(0.05)
                code = 503
                emit(path, rid, "error", "payment_timeout", "Simulated payment timeout")
            elif path == "/checkout":
                time.sleep(0.05)
                code = 200
            level = "error" if code >= 500 else "warn" if code >= 400 else "info"
            emit(path, rid, level, "request_completed", "Request completed", code)
            self.reply(code, f"{code} request_id={rid}\n".encode(), rid)
        finally:
            elapsed = time.monotonic() - began
            with lock:
                busy -= 1
                counts[code] += 1
                observations += 1
                duration_sum += elapsed
                for limit in BUCKETS:
                    if elapsed <= limit:
                        bucket[limit] += 1
            slots.release()

    def log_message(self, fmt, *args):
        pass

if __name__ == "__main__":
    if LOG_DIR:
        os.makedirs(LOG_DIR, exist_ok=True)
    ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()
OBSERVABILITY_FILE_11_END

mkdir -p -- "$STAGE/checkout-logging"
cat > "$STAGE/checkout-logging/compose.yaml" <<'OBSERVABILITY_FILE_12_END'
services:
  checkout-demo:
    build: .
    image: observability-checkout-logging:lab
    container_name: checkout-logging
    restart: unless-stopped
    ports:
      - "0.0.0.0:8080:8080"
    volumes:
      - ../observability-logs:/logs
OBSERVABILITY_FILE_12_END

mkdir -p -- "$STAGE/checkout-metrics"
cat > "$STAGE/checkout-metrics/.dockerignore" <<'OBSERVABILITY_FILE_14_END'
logs/
__pycache__/
*.pyc
OBSERVABILITY_FILE_14_END

mkdir -p -- "$STAGE/checkout-metrics"
cat > "$STAGE/checkout-metrics/Dockerfile" <<'OBSERVABILITY_FILE_15_END'
FROM python:3.12-alpine
WORKDIR /app
COPY app.py .
CMD ["python", "-u", "app.py"]
OBSERVABILITY_FILE_15_END

mkdir -p -- "$STAGE/checkout-metrics"
cat > "$STAGE/checkout-metrics/app.py" <<'OBSERVABILITY_FILE_16_END'
"""Small teaching app: metrics + NDJSON logs. Not production server code."""
import os
import json
import time
import threading
from collections import Counter
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from uuid import uuid4

PORT = int(os.getenv("APP_PORT", "8080"))
LOG_DIR = os.getenv("LOG_DIR", "/logs")
CAPACITY = 4
BUCKETS = (0.1, 0.25, 0.5, 1, 2.5, 5)
CODES = (200, 404, 503)
lock = threading.Lock()
log_lock = threading.Lock()
slots = threading.BoundedSemaphore(CAPACITY)
counts = Counter({status: 0 for status in CODES})
bucket = Counter({limit: 0 for limit in BUCKETS})
observations = 0
duration_sum = 0.0
busy = 0
queued = 0

def emit(path, rid, level, action, msg, code=None):
    event = {
        "event_time": datetime.now(timezone.utc).isoformat(timespec="milliseconds"),
        "service": {"name": "checkout-demo"},
        "log": {"level": level},
        "event": {"action": action},
        "url": {"path": path},
        "http": {"request": {"id": rid}},
        "message": msg,
    }
    if code is not None:
        event["http"]["response"] = {"status_code": code}
    line = json.dumps(event)
    with log_lock:
        print(line, flush=True)
        if LOG_DIR:
            with open(os.path.join(LOG_DIR, "demo.ndjson"), "a", encoding="utf-8") as file:
                file.write(line + "\n")

def metrics():
    with lock:
        lines = [
            "# HELP checkout_requests_total Completed checkout requests by status.",
            "# TYPE checkout_requests_total counter",
        ]
        lines += [f'checkout_requests_total{{status="{code}"}} {counts[code]}' for code in CODES]
        lines += [
            "# HELP checkout_request_duration_seconds End-to-end request duration.",
            "# TYPE checkout_request_duration_seconds histogram",
        ]
        lines += [f'checkout_request_duration_seconds_bucket{{le="{limit}"}} {bucket[limit]}' for limit in BUCKETS]
        lines += [
            f'checkout_request_duration_seconds_bucket{{le="+Inf"}} {observations}',
            f"checkout_request_duration_seconds_sum {duration_sum}",
            f"checkout_request_duration_seconds_count {observations}",
            "# HELP checkout_workers_busy Occupied checkout worker slots.",
            "# TYPE checkout_workers_busy gauge",
            f"checkout_workers_busy {busy}",
            "# HELP checkout_worker_capacity Maximum checkout worker slots.",
            "# TYPE checkout_worker_capacity gauge",
            f"checkout_worker_capacity {CAPACITY}",
            "# HELP checkout_queue_waiting Requests waiting for a worker slot.",
            "# TYPE checkout_queue_waiting gauge",
            f"checkout_queue_waiting {queued}",
        ]
        return ("\n".join(lines) + "\n").encode()

class Handler(BaseHTTPRequestHandler):
    def reply(self, code, payload, rid=None, content="text/plain"):
        self.send_response(code)
        self.send_header("Content-Type", content)
        self.send_header("Content-Length", str(len(payload)))
        if rid:
            self.send_header("X-Request-ID", rid)
        self.end_headers()
        self.wfile.write(payload)

    def do_GET(self):
        global busy, queued, observations, duration_sum
        path = self.path.split("?", 1)[0]
        if path == "/metrics":
            return self.reply(200, metrics(), content="text/plain; version=0.0.4; charset=utf-8")

        rid = uuid4().hex[:12]
        emit(path, rid, "info", "request_received", "Request received")
        if path == "/health":
            emit(path, rid, "info", "request_completed", "Request completed", 200)
            return self.reply(200, f"200 request_id={rid}\n".encode(), rid)

        began = time.monotonic()
        with lock:
            queued += 1
        slots.acquire()
        with lock:
            queued -= 1
            busy += 1
        code = 404
        try:
            if path == "/checkout/slow":
                time.sleep(2)
                code = 200
            elif path == "/checkout/fail":
                time.sleep(0.05)
                code = 503
                emit(path, rid, "error", "payment_timeout", "Simulated payment timeout")
            elif path == "/checkout":
                time.sleep(0.05)
                code = 200
            level = "error" if code >= 500 else "warn" if code >= 400 else "info"
            emit(path, rid, level, "request_completed", "Request completed", code)
            self.reply(code, f"{code} request_id={rid}\n".encode(), rid)
        finally:
            elapsed = time.monotonic() - began
            with lock:
                busy -= 1
                counts[code] += 1
                observations += 1
                duration_sum += elapsed
                for limit in BUCKETS:
                    if elapsed <= limit:
                        bucket[limit] += 1
            slots.release()

    def log_message(self, fmt, *args):
        pass

if __name__ == "__main__":
    if LOG_DIR:
        os.makedirs(LOG_DIR, exist_ok=True)
    ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()
OBSERVABILITY_FILE_16_END

mkdir -p -- "$STAGE/checkout-metrics"
cat > "$STAGE/checkout-metrics/compose.yaml" <<'OBSERVABILITY_FILE_17_END'
services:
  checkout-demo:
    build: .
    image: observability-checkout-metrics:lab
    container_name: checkout-metrics
    restart: unless-stopped
    ports:
      - "0.0.0.0:8082:8080"
    volumes:
      - ./logs:/logs
OBSERVABILITY_FILE_17_END

mkdir -p -- "$STAGE/elasticsearch"
cat > "$STAGE/elasticsearch/compose.yaml" <<'OBSERVABILITY_FILE_19_END'
services:
  elasticsearch:
    image: docker.elastic.co/elasticsearch/elasticsearch:9.6.0
    container_name: elasticsearch
    restart: unless-stopped
    environment:
      discovery.type: single-node
      xpack.security.enabled: "false"
    mem_limit: 2g
    ports:
      - "0.0.0.0:9200:9200"
    volumes:
      - elasticsearch_data:/usr/share/elasticsearch/data

volumes:
  elasticsearch_data:

networks:
  default:
    name: observability
    external: true
OBSERVABILITY_FILE_19_END

mkdir -p -- "$STAGE/filebeat"
cat > "$STAGE/filebeat/compose.yaml" <<'OBSERVABILITY_FILE_21_END'
services:
  filebeat:
    image: docker.elastic.co/beats/filebeat:9.6.0
    container_name: filebeat
    restart: unless-stopped
    user: root
    command: ["filebeat", "-e"]
    volumes:
      - ./filebeat.yml:/usr/share/filebeat/filebeat.yml:ro
      - ../observability-logs:/logs:ro
      - filebeat_data:/usr/share/filebeat/data

volumes:
  filebeat_data:

networks:
  default:
    name: observability
    external: true
OBSERVABILITY_FILE_21_END

mkdir -p -- "$STAGE/filebeat"
cat > "$STAGE/filebeat/filebeat.yml" <<'OBSERVABILITY_FILE_22_END'
filebeat.inputs:
  - type: filestream
    id: application-logs
    paths:
      - /logs/*.ndjson
    parsers:
      - ndjson:
          target: ""
          overwrite_keys: true
          add_error_key: true

processors:
  - timestamp:
      field: event_time
      layouts:
        - "2006-01-02T15:04:05.999Z07:00"

output.elasticsearch:
  hosts:
    - http://elasticsearch:9200
OBSERVABILITY_FILE_22_END

mkdir -p -- "$STAGE/grafana"
cat > "$STAGE/grafana/.env.smtp.example" <<'OBSERVABILITY_FILE_24_END'
# Copy to .env.smtp, chmod 600. Lab-only Mailpit, no authentication or TLS.
# Never use these settings for production SMTP.
GF_SMTP_ENABLED=true
GF_SMTP_HOST=127.0.0.1:1025
GF_SMTP_FROM_ADDRESS=grafana@lab.example
GF_SMTP_FROM_NAME="Observability Lab"
GF_SMTP_STARTTLS_POLICY=NoStartTLS
OBSERVABILITY_FILE_24_END

mkdir -p -- "$STAGE/grafana"
cat > "$STAGE/grafana/.gitignore" <<'OBSERVABILITY_FILE_25_END'
.env.smtp
OBSERVABILITY_FILE_25_END

mkdir -p -- "$STAGE/grafana"
cat > "$STAGE/grafana/compose.smtp.yaml" <<'OBSERVABILITY_FILE_26_END'
services:
  grafana:
    env_file:
      - .env.smtp
OBSERVABILITY_FILE_26_END

mkdir -p -- "$STAGE/grafana"
cat > "$STAGE/grafana/compose.yaml" <<'OBSERVABILITY_FILE_27_END'
services:
  grafana:
    image: grafana/grafana:13.4.0-ubuntu
    container_name: grafana
    restart: unless-stopped
    network_mode: host
    environment:
      GF_SERVER_HTTP_ADDR: 0.0.0.0
    volumes:
      - grafana_data:/var/lib/grafana

volumes:
  grafana_data:
OBSERVABILITY_FILE_27_END

mkdir -p -- "$STAGE/kibana"
cat > "$STAGE/kibana/compose.yaml" <<'OBSERVABILITY_FILE_29_END'
services:
  kibana:
    image: docker.elastic.co/kibana/kibana:9.6.0
    container_name: kibana
    restart: unless-stopped
    environment:
      ELASTICSEARCH_HOSTS: '["http://elasticsearch:9200"]'
    mem_limit: 2g
    ports:
      - "0.0.0.0:5601:5601"

networks:
  default:
    name: observability
    external: true
OBSERVABILITY_FILE_29_END

mkdir -p -- "$STAGE/node-exporter"
cat > "$STAGE/node-exporter/compose.yaml" <<'OBSERVABILITY_FILE_31_END'
services:
  node-exporter:
    image: prom/node-exporter:v1.13.1
    container_name: node-exporter
    restart: unless-stopped
    network_mode: host
    pid: host
    command:
      - --path.rootfs=/host
      - --web.listen-address=0.0.0.0:9100
    volumes:
      - /:/host:ro,rslave
OBSERVABILITY_FILE_31_END

mkdir -p -- "$STAGE/observability-lab"
cat > "$STAGE/observability-lab/README.md" <<'OBSERVABILITY_FILE_33_END'
# Observability Bootcamp — Linux VM lab

Tool versions align with chapters 5–9 (Kuma uses the major v2 tag; pin the tested patch before recording). Every tool has its own directory and
`compose.yaml`. Application images are built locally from the complete source
code and Dockerfiles. The script never removes existing containers, volumes,
or Docker configuration files. Generated files are root-owned when prepared
with sudo; edit them with sudo.

**PRIVATE LAB ONLY.** Elasticsearch security is disabled for synthetic data.
Published ports bind to 0.0.0.0 (all IPv4 interfaces) on the VM for direct
access from your laptop on an isolated trusted private network. Elasticsearch
and APM are unauthenticated: never expose ports to the Internet or untrusted
networks. Restrict access at the network boundary, including Docker-published
ports. Node Exporter has read-only access to the host filesystem, host PID
namespace and host networking. Kuma uses host networking to check Checkout
on loopback. Internal scrape targets and Docker service names are unchanged.
Full stack is designed for native Docker Engine on Ubuntu Linux, not Docker
Desktop or rootless Docker. Recommended starting resources: 8 GB RAM and
20 GB free disk; 12 GB RAM is more comfortable for the full stack. Monitor
Elastic's disk use; no ILM cleanup policy is configured.

## Start in phases (default root: /opt)

```bash
sudo /opt/observability-lab/labctl.sh pull
sudo /opt/observability-lab/labctl.sh up 5
sudo /opt/observability-lab/labctl.sh test 5
sudo /opt/observability-lab/labctl.sh up 6
sudo /opt/observability-lab/labctl.sh up 8
sudo /opt/observability-lab/labctl.sh test 8
sudo /opt/observability-lab/labctl.sh up 9
sudo /opt/observability-lab/labctl.sh test 9
```

Or start individual tools, for example:

```bash
cd /opt/prometheus
sudo docker compose up -d
sudo docker compose logs --tail=80
```

To present Prometheus from an empty configuration, copy the initial example
over prometheus.yml before first start, then add node, cadvisor and checkout targets
during the lessons; the generated default file already includes all three.
If editing the active configuration with an editor that atomically replaces
the file, use `docker compose up -d --force-recreate prometheus` to refresh
the bind mount. The chapter 5 smoke test expects all three targets UP.

Grafana data source: Prometheus, URL http://127.0.0.1:9090.
Initial login: admin/admin (change password on first login).
Grafana dashboards and alert rules are intentionally NOT pre-created:
the lessons demonstrate their creation.

## Traffic

```bash
curl -i http://127.0.0.1:8082/checkout
curl -i http://127.0.0.1:8082/checkout/fail
curl -i http://127.0.0.1:8082/checkout/slow
curl -fsS http://127.0.0.1:8082/metrics
sudo /opt/observability-lab/labctl.sh traffic
sudo /opt/observability-lab/labctl.sh load

curl -i http://127.0.0.1:8080/checkout/fail
curl -i http://127.0.0.1:8081/order/normal
curl -i http://127.0.0.1:8081/order/slow
curl -i http://127.0.0.1:8081/order/fail
```

Checkout stores NDJSON at `/opt/observability-logs/demo.ndjson` in the
logging lesson; APM logs appear in `order-api.ndjson` and
`payment-api.ndjson` in the same folder. Filebeat reads all three. Metrics
use a separate Checkout instance on port 8082. APM Order calls Payment on the
private shared Docker network; Payment has no published host port.

## Uptime Kuma (end of chapter 5)

If an earlier version of this setup is already installed, run the new script
with `--add-kuma`. This adds only Kuma and updates unmodified v1 helper/guide
files with backups; unrelated and customized configuration is left alone.

For filming, start Kuma **after** Checkout metrics; the convenience command
`labctl.sh up 5` starts the entire chapter stack including cAdvisor, Mailpit and Kuma.

```bash
cd /opt/uptime-kuma
sudo docker compose up -d
sudo docker compose ps
sudo /opt/observability-lab/labctl.sh test kuma
```

Open http://VM_IP:3001 from the trusted private network. Create the initial admin
account, then create two HTTP(s) monitors (30-second interval for the lab):

- Checkout Health: http://127.0.0.1:8082/health
- Checkout Request: http://127.0.0.1:8082/checkout

To demonstrate loss of availability, stop the metrics instance from its own
Compose directory, wait until Kuma sees DOWN, and start it again. Only use
the synthetic Checkout app in the private lab.

```bash
cd /opt/checkout-metrics
sudo docker compose stop checkout-demo
# Wait for the next failed checks in the Kuma UI.
sudo docker compose start checkout-demo
# Wait for successful checks in the Kuma UI.
```

Kuma's account, monitors and history persist in the named volume. It is
deliberately not preconfigured to allow learners to set up monitors during
the recorded lesson. The smoke test checks web UI and target reachability,
not configured monitor state or notification delivery.

## cAdvisor and Mailpit (chapter 5)

See /opt/cadvisor/README.md and /opt/mailpit/README.md. Start individually with labctl.sh up cadvisor and up mailpit. The full Prometheus config includes cadvisor on 127.0.0.1:8083. For an existing installation, copy only the new directories and merge the scrape job; preserve data volumes. For Docker monitoring in Kuma, opt in only on the dedicated VM: cd /opt/uptime-kuma; sudo docker compose -f compose.yaml -f compose.docker.yaml up -d. Socket access is powerful even with :ro; remove the overlay after the demo.

## SMTP in Grafana (chapter 7)

```bash
cd /opt/grafana
[ -e .env.smtp ] || sudo install -m 600 .env.smtp.example .env.smtp
 # Review existing SMTP settings privately; use the lab example for Mailpit
sudo docker compose -f compose.yaml -f compose.smtp.yaml up -d
```

The example uses Mailpit on 127.0.0.1:1025 without auth or TLS; open http://VM_IP:8025 to view test messages. Use a real authenticated TLS provider only for production.
Do not paste real credentials into slides or commit them to Git. If the
file exists, labctl uses the SMTP overlay. Send a test from Grafana's
Contact points, then create the alert rule in the lesson.

## Access from the laptop

Find the private VM IPv4 address with `ip -br -4 addr`. On your laptop, open
http://VM_IP:9090 (Prometheus), http://VM_IP:9100/metrics (Node Exporter),
http://VM_IP:8083 (cAdvisor), http://VM_IP:8025 (Mailpit), http://VM_IP:3000 (Grafana), http://VM_IP:3001 (Kuma), http://VM_IP:5601 (Kibana),
http://VM_IP:9200 (Elasticsearch), http://VM_IP:8200 (APM Server),
http://VM_IP:8082/health (Checkout Metrics), http://VM_IP:8080/health (Checkout Logging)
or http://VM_IP:8081/health (Order API). Replace VM_IP with your actual IP.
No SSH tunnel is needed on the isolated private network. VM-local curl commands
still use 127.0.0.1; Payment API and Filebeat remain internal.

Optional loopback-only mode: change the host listener and published host port
bind addresses in the ten Compose files back to 127.0.0.1 before startup (do
not change the APM Server container listener or internal targets). Then create
tunnels from your laptop (replace SSH_USER and VM_IP):

```bash
ssh -N -L 9090:127.0.0.1:9090 -L 3000:127.0.0.1:3000 -L 3001:127.0.0.1:3001 -L 5601:127.0.0.1:5601 -L 9200:127.0.0.1:9200 SSH_USER@VM_IP
```

In the optional tunnel mode, use localhost:9090, localhost:3000, localhost:3001 and localhost:5601 in your browser.

## Status and safe shutdown

```bash
sudo /opt/observability-lab/labctl.sh status
sudo /opt/observability-lab/labctl.sh stop all
```

Docker data volumes remain intact. Don't use `down -v` unless you
deliberately want to delete that project's data. `pull` and builds may need
a working registry/mirror and PyPI connectivity on the VM. No changes are
made to /etc/docker/daemon.json, DNS or registry mirrors. Pull images and
build the Python apps before recording. Direct dependencies are pinned
but transitive dependencies/base image patch tags are not fully locked.

## Official documentation

- https://docs.docker.com/compose/how-tos/networking/
- https://prometheus.io/docs/prometheus/latest/installation/
- https://github.com/prometheus/node_exporter#docker
- https://grafana.com/docs/grafana/latest/setup-grafana/installation/docker/
- https://www.elastic.co/docs/deploy-manage/deploy/self-managed/install-elasticsearch-docker-prod
- https://www.elastic.co/docs/reference/beats/filebeat/running-on-docker
- https://www.elastic.co/docs/solutions/observability/apm/apm-server/binary
- https://github.com/louislam/uptime-kuma/wiki/Environment-Variables
- https://github.com/louislam/uptime-kuma
OBSERVABILITY_FILE_33_END

mkdir -p -- "$STAGE/observability-lab"
cat > "$STAGE/observability-lab/labctl.sh" <<'OBSERVABILITY_FILE_34_END'
#!/usr/bin/env bash
# Control the independent Linux VM lab projects. Stops never remove volumes.
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
PROJECTS=(prometheus node-exporter cadvisor checkout-metrics mailpit uptime-kuma grafana elasticsearch kibana checkout-logging filebeat apm-server apm-demo)

say() { printf '\n[lab] %s\n' "$*"; }
die() { printf '\n[lab] ERROR: %s\n' "$*" >&2; exit 1; }
usage() {
  cat <<'HELP'
Usage: labctl.sh COMMAND [5|6|8|9|kuma|cadvisor|mailpit|all]
  pull          Pull all tool/base images and build both demo applications
  validate      Validate all Compose files without printing secrets
  up 5          Prometheus, Node Exporter, cAdvisor, Checkout metrics, Mailpit, Uptime Kuma
  up kuma       Start only Uptime Kuma (no Docker socket overlay)
  up cadvisor   Start only cAdvisor
  up mailpit    Start only Mailpit
  up 6          Metrics stack + Grafana (chapter 7 also uses Grafana)
  up 8          Elasticsearch, Kibana, Checkout logs, Filebeat
  up 9          Logging stack + APM Server, Order and Payment APIs
  up all        Start all services in dependency order
  test 5|6|8|9  Run chapter smoke tests (services must be running)
  test kuma     Check Kuma web UI and Checkout health endpoint
  test cadvisor Check cAdvisor metrics endpoint
  test mailpit  Check Mailpit web UI
  test all      Run every smoke test, including ingestion and trace correlation
  status        List containers for all the lab projects
  stop all      Stop lab containers without deleting data or volumes
  traffic       Send normal and failed Checkout metric requests
  load          Concurrent slow Checkout requests (four workers + queue)
HELP
}
if [[ ${1:-} == "-h" || ${1:-} == "--help" || $# == 0 ]]; then usage; exit 0; fi
command -v docker >/dev/null || die "Docker is missing. Run the setup script first."
docker info >/dev/null 2>&1 || die "Cannot connect to Docker. Use sudo or check the Docker service."
docker compose version >/dev/null 2>&1 || die "Docker Compose v2 plugin is missing."

compose() {
  local project=$1; shift
  local opts=(-f "$ROOT/$project/compose.yaml")
  if [[ $project == grafana && -f "$ROOT/grafana/.env.smtp" ]]; then
    opts+=(-f "$ROOT/grafana/compose.smtp.yaml")
  fi
  docker compose --project-directory "$ROOT/$project" "${opts[@]}" "$@"
}
ensure_network() {
  if docker network inspect observability >/dev/null 2>&1; then
    [[ "$(docker network inspect -f '{{.Driver}}' observability)" == bridge ]] ||
      die "A network named observability exists but is not a bridge network."
  else
    docker network create --label com.observability.bootcamp=true observability >/dev/null
  fi
}
check_container() {
  local container=$1 project=$2 working_dir
  if docker inspect --type container "$container" >/dev/null 2>&1; then
    working_dir=$(docker inspect --type container -f '{{index .Config.Labels "com.docker.compose.project.working_dir"}}' "$container")
    [[ "$working_dir" == "$ROOT/$project" ]] ||
      die "Container '$container' belongs to another project ($working_dir); do not remove it automatically."
  fi
}
guard_project() {
  local project=$1
  case "$project" in
    apm-demo)
      check_container order-api apm-demo
      check_container payment-api apm-demo ;;
    *) check_container "$project" "$project" ;;
  esac
}
up_project() {
  local project=$1; shift
  guard_project "$project"
  say "Starting $project"
  compose "$project" config --quiet
  compose "$project" up -d "$@"
}
wait_for() {
  local label=$1 seconds=$2; shift 2
  local deadline=$((SECONDS + seconds))
  while ! "$@" >/dev/null 2>&1; do
    (( SECONDS < deadline )) || die "Timed out waiting for $label. Inspect the relevant 'docker compose logs --tail=80'."
    sleep 2
  done
  printf '[OK] %s\n' "$label"
}
http_ok() { curl -fsS --max-time 5 "$1" >/dev/null; }
es_ready() {
  curl -fsS --max-time 5 'http://127.0.0.1:9200/_cluster/health?wait_for_status=yellow&timeout=3s' |
    python3 -c 'import json,sys; d=json.load(sys.stdin); assert not d.get("timed_out") and d.get("status") in ("yellow","green")'
}
kibana_ok() {
  curl -fsS --max-time 5 http://127.0.0.1:5601/api/status |
    python3 -c 'import json,sys; assert json.load(sys.stdin)["status"]["overall"]["level"] == "available"'
}
prom_has_all_targets() {
  curl -fsS --max-time 5 --get http://127.0.0.1:9090/api/v1/query --data-urlencode 'query=up' |
    python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["status"]=="success"; up={r["metric"].get("job") for r in d["data"]["result"] if r["value"][1]=="1"}; assert {"prometheus","node","checkout","cadvisor"} <= up'
}
es_count() {
  local pattern=$1 field=$2 value=$3
  local query
  query=$(python3 -c 'import json,sys; print(json.dumps({"query":{"term":{sys.argv[1]:sys.argv[2]}}}))' "$field" "$value")
  curl -fsS --max-time 5 -X POST "http://127.0.0.1:9200/${pattern}/_count" \
    -H 'Content-Type: application/json' --data-binary "$query" |
    python3 -c 'import json,sys; assert json.load(sys.stdin)["count"] > 0'
}
trace_has_services() {
  local id=$1
  local query
  query=$(python3 -c 'import json,sys; print(json.dumps({"size":0,"query":{"term":{"trace.id":sys.argv[1]}},"aggs":{"services":{"terms":{"field":"service.name","size":10}}}}))' "$id")
  curl -fsS --max-time 5 -X POST "http://127.0.0.1:9200/traces-apm-*/_search" \
    -H 'Content-Type: application/json' --data-binary "$query" |
    python3 -c 'import json,sys; d=json.load(sys.stdin); assert {"order-api","payment-api"} <= {x["key"] for x in d["aggregations"]["services"]["buckets"]}'
}

up5() {
  up_project prometheus
  wait_for 'Prometheus' 90 http_ok http://127.0.0.1:9090/-/ready
  compose prometheus exec -T prometheus promtool check config /etc/prometheus/prometheus.yml
  up_project node-exporter
  wait_for 'Node Exporter' 90 http_ok http://127.0.0.1:9100/metrics
  up_cadvisor
  up_project checkout-metrics --build
  wait_for 'Checkout metrics' 90 http_ok http://127.0.0.1:8082/health
  up_mailpit
  up_kuma
}
up_cadvisor() {
  up_project cadvisor
  wait_for "cAdvisor metrics" 90 http_ok http://127.0.0.1:8083/metrics
}
up_mailpit() {
  up_project mailpit
  wait_for "Mailpit web UI" 90 http_ok http://127.0.0.1:8025/
}
up_kuma() {
  up_project uptime-kuma
  wait_for 'Uptime Kuma web UI' 120 http_ok http://127.0.0.1:3001/
  say 'Create the initial account and HTTP monitors manually in the lesson.'
}
up6() {
  up5
  up_project grafana
  wait_for 'Grafana' 120 http_ok http://127.0.0.1:3000/api/health
}
up8() {
  ensure_network
  local count
  count=$(sysctl -n vm.max_map_count 2>/dev/null || echo 0)
  (( count >= 1048576 )) || die "Apply the setup script first: vm.max_map_count must be >=1048576."
  up_project elasticsearch
  wait_for 'Elasticsearch' 240 es_ready
  up_project kibana
  wait_for 'Kibana available' 360 kibana_ok
  up_project checkout-logging --build
  wait_for 'Checkout logging' 90 http_ok http://127.0.0.1:8080/health
  up_project filebeat
  compose filebeat exec -T filebeat filebeat test config -e
  compose filebeat exec -T filebeat filebeat test output -e
}
up9extra() {
  ensure_network
  up_project apm-server
  wait_for 'APM Server listener' 120 http_ok http://127.0.0.1:8200/
  up_project apm-demo --build
  wait_for 'Order API' 90 http_ok http://127.0.0.1:8081/health
}
up9() { up8; up9extra; }

expected() {
  local status=$1 url=$2 actual; shift 2
  actual=$(curl -sS --max-time 15 -o /dev/null -w '%{http_code}' "$@" "$url")
  [[ "$actual" == "$status" ]] || die "$url returned $actual, expected $status."
  printf '[OK] HTTP %s %s\n' "$status" "$url"
}
test5() {
  say 'Testing the metrics pipeline'
  wait_for 'Prometheus readiness' 30 http_ok http://127.0.0.1:9090/-/ready
  wait_for 'All four Prometheus targets UP' 90 prom_has_all_targets
  expected 200 http://127.0.0.1:8082/checkout
  expected 503 http://127.0.0.1:8082/checkout/fail
  expected 200 http://127.0.0.1:8082/checkout/slow
  local metrics
  metrics=$(curl -fsS --max-time 5 http://127.0.0.1:8082/metrics)
  grep -q '^checkout_requests_total{status="503"}' <<<"$metrics"
  grep -q '^checkout_request_duration_seconds_bucket{' <<<"$metrics"
  grep -q '^checkout_workers_busy ' <<<"$metrics"
  grep -q '^checkout_queue_waiting ' <<<"$metrics"
  printf '[OK] Counter, Histogram and Gauge exposed\n'
  test_cadvisor
  test_mailpit
  test_kuma
}
test_cadvisor() { wait_for "cAdvisor metrics" 30 http_ok http://127.0.0.1:8083/metrics; }
test_mailpit() { wait_for "Mailpit UI" 30 http_ok http://127.0.0.1:8025/; }
test_kuma() {
  wait_for 'Uptime Kuma web UI' 30 http_ok http://127.0.0.1:3001/
  expected 200 http://127.0.0.1:8082/health
  expected 200 http://127.0.0.1:8082/checkout
  say 'UI and target endpoints reachable; configure and verify the monitors manually.'
}
test6() {
  test5
  wait_for 'Grafana health API' 30 http_ok http://127.0.0.1:3000/api/health
  say 'Grafana data source/dashboard and SMTP are intentionally configured in the lessons.'
}
test8() {
  say 'Testing the file log pipeline'
  wait_for 'Elasticsearch' 60 http_ok http://127.0.0.1:9200/
  wait_for 'Kibana available' 120 kibana_ok
  compose filebeat exec -T filebeat filebeat test config -e
  compose filebeat exec -T filebeat filebeat test output -e
  local header id
  header=$(mktemp)
  expected 503 http://127.0.0.1:8080/checkout/fail -D "$header"
  id=$(awk -F ': *' 'tolower($1)=="x-request-id"{gsub(/\r/,"",$2);print $2}' "$header")
  rm -f -- "$header"
  [[ "$id" =~ ^[0-9a-f]{12}$ ]] || die 'No valid X-Request-ID from the Checkout app.'
  for _ in {1..8}; do curl -fsS --max-time 10 http://127.0.0.1:8080/checkout >/dev/null; done
  wait_for "Filebeat indexed Request ID $id" 180 es_count 'filebeat-*' 'http.request.id' "$id"
}
test9extra() {
  say 'Testing APM tracing and log correlation'
  wait_for 'APM Server listener' 30 http_ok http://127.0.0.1:8200/
  wait_for 'Order API' 30 http_ok http://127.0.0.1:8081/health
  local normal id
  normal=$(curl -fsS --max-time 10 http://127.0.0.1:8081/order/normal)
  id=$(python3 -c 'import json,sys; print(json.load(sys.stdin)["trace_id"] or "")' <<<"$normal")
  [[ "$id" =~ ^[0-9a-f]{32}$ ]] || die "Order returned no valid trace_id; inspect APM agent configuration."
  expected 200 http://127.0.0.1:8081/order/slow
  expected 502 http://127.0.0.1:8081/order/fail
  for _ in {1..6}; do curl -fsS --max-time 10 http://127.0.0.1:8081/order/normal >/dev/null; done
  wait_for "Trace $id contains Order and Payment" 240 trace_has_services "$id"
  wait_for "Filebeat indexed log with Trace ID $id" 180 es_count 'filebeat-*' 'trace.id' "$id"
}
test9() { test8; test9extra; }

pull_all() {
  say 'Pulling tool images and Python base images'
  for project in prometheus node-exporter cadvisor mailpit uptime-kuma grafana elasticsearch kibana filebeat apm-server; do
    compose "$project" pull
  done
  docker pull python:3.12-alpine
  docker pull python:3.12-slim
  say 'Building both Checkout containers and the Order/Payment app'
  for project in checkout-metrics checkout-logging apm-demo; do
    compose "$project" build
  done
}
validate_all() {
  for project in "${PROJECTS[@]}"; do
    compose "$project" config --quiet
    printf '[OK] Compose syntax: %s\n' "$project"
  done
}
status_all() {
  for project in "${PROJECTS[@]}"; do
    say "$project"
    compose "$project" ps -a
  done
}
stop_all() {
  local i
  for ((i=${#PROJECTS[@]}-1;i>=0;i--)); do
    guard_project "${PROJECTS[i]}"
    compose "${PROJECTS[i]}" stop
  done
}
traffic() {
  say '15 normal + 15 failed requests over ~15 seconds'
  for _ in {1..15}; do
    curl -fsS --max-time 10 http://127.0.0.1:8082/checkout >/dev/null
    curl -sS --max-time 10 http://127.0.0.1:8082/checkout/fail >/dev/null
    sleep 1
  done
}
load() {
  say '80 slow requests, 8 concurrent clients, 4 worker slots (~40 seconds)'
  seq 1 80 | xargs -P 8 -I{} curl -fsS --max-time 20 -o /dev/null http://127.0.0.1:8082/checkout/slow
}

case "$1" in
  pull) pull_all ;;
  validate) validate_all ;;
  up)
    case "${2:-all}" in
      5) up5 ;;
      kuma) up_kuma ;;
      cadvisor) up_cadvisor ;;
      mailpit) up_mailpit ;;
      6|7) up6 ;;
      8) up8 ;;
      9) up9 ;;
      all) up6; up9 ;;
      *) die 'Use up 5, 6, 8, 9, kuma, cadvisor, mailpit or all.' ;;
    esac ;;
  test)
    case "${2:-all}" in
      5) test5 ;;
      kuma) test_kuma ;;
      cadvisor) test_cadvisor ;;
      mailpit) test_mailpit ;;
      6|7) test6 ;;
      8) test8 ;;
      9) test9 ;;
      all) test6; test9 ;;
      *) die 'Use test 5, 6, 8, 9, kuma, cadvisor, mailpit or all.' ;;
    esac ;;
  status) status_all ;;
  stop) [[ "${2:-all}" == all ]] || die 'Use stop all or docker compose stop in one project.'; stop_all ;;
  traffic) traffic ;;
  load) load ;;
  *) usage; die "Unknown command: $1" ;;
esac
OBSERVABILITY_FILE_34_END

mkdir -p -- "$STAGE/prometheus"
cat > "$STAGE/prometheus/compose.yaml" <<'OBSERVABILITY_FILE_36_END'
services:
  prometheus:
    image: prom/prometheus:v3.13.7
    container_name: prometheus
    restart: unless-stopped
    network_mode: host
    command:
      - --config.file=/etc/prometheus/prometheus.yml
      - --storage.tsdb.path=/prometheus
      - --storage.tsdb.retention.time=7d
      - --web.listen-address=0.0.0.0:9090
    volumes:
      - ./prometheus.yml:/etc/prometheus/prometheus.yml:ro
      - prometheus_data:/prometheus

volumes:
  prometheus_data:
OBSERVABILITY_FILE_36_END

mkdir -p -- "$STAGE/prometheus"
cat > "$STAGE/prometheus/prometheus.initial.yml" <<'OBSERVABILITY_FILE_37_END'
global:
  scrape_interval: 15s

scrape_configs:
  - job_name: prometheus
    static_configs:
      - targets: ["127.0.0.1:9090"]
OBSERVABILITY_FILE_37_END

mkdir -p -- "$STAGE/prometheus"
cat > "$STAGE/prometheus/prometheus.yml" <<'OBSERVABILITY_FILE_38_END'
global:
  scrape_interval: 15s

scrape_configs:
  - job_name: prometheus
    static_configs:
      - targets: ["127.0.0.1:9090"]

  # Start Node Exporter in chapter 5.
  - job_name: node
    static_configs:
      - targets: ["127.0.0.1:9100"]

  # Start the Checkout application in the application metrics lesson.
  - job_name: checkout
    static_configs:
      - targets: ["127.0.0.1:8082"]

  # Start cAdvisor in the container metrics lesson.
  - job_name: cadvisor
    static_configs:
      - targets: ["127.0.0.1:8083"]
OBSERVABILITY_FILE_38_END

mkdir -p -- "$STAGE/uptime-kuma"
cat > "$STAGE/uptime-kuma/compose.yaml" <<'OBSERVABILITY_FILE_40_END'
services:
  uptime-kuma:
    image: louislam/uptime-kuma:2
    container_name: uptime-kuma
    restart: unless-stopped
    network_mode: host
    environment:
      UPTIME_KUMA_HOST: "0.0.0.0"
    volumes:
      - kuma_data:/app/data

volumes:
  kuma_data:
OBSERVABILITY_FILE_40_END

# End of the embedded lab files.

# Only byte-identical v1 helper/guide can be upgraded automatically.
mkdir -p -- "$STAGE/cadvisor"
cat > "$STAGE/cadvisor/compose.yaml" <<'OBSERVABILITY_ADDON_CADVISOR_COMPOSE_YAML'
services:
  cadvisor:
    image: ghcr.io/google/cadvisor:0.55.0
    container_name: cadvisor
    restart: unless-stopped
    privileged: true
    ports:
      - "0.0.0.0:8083:8080"
    volumes:
      - /:/rootfs:ro
      - /var/run:/var/run:ro
      - /sys:/sys:ro
      - /var/lib/docker:/var/lib/docker:ro
    devices:
      - /dev/kmsg:/dev/kmsg
OBSERVABILITY_ADDON_CADVISOR_COMPOSE_YAML

mkdir -p -- "$STAGE/cadvisor"
cat > "$STAGE/cadvisor/README.md" <<'OBSERVABILITY_ADDON_CADVISOR_README_MD'
# cAdvisor — Chapter 5

Node Exporter reports Linux host resources. cAdvisor exposes CPU, memory, filesystem and network metrics for containers, letting Prometheus retain their history and Grafana visualize usage.

## Start

On the isolated Linux Docker VM (native, rootful Docker; default Docker data root and /dev/kmsg):

```bash
cd /opt/cadvisor
sudo docker compose up -d
sudo docker compose ps
curl -fsS http://127.0.0.1:8083/metrics | head -n 20
sudo docker stats --no-stream
```

Open http://VM_IP:8083 from your laptop to inspect cAdvisor. Port 8083 avoids the application on port 8080. The Docker root path can be checked with `sudo docker info --format '{{.DockerRootDir}}'`; adjust the mount if it differs.

**Security:** this lab uses a privileged container, host filesystem mounts and access to Docker runtime information. Even read-only mounts of a Unix socket do not restrict API operations. Run only on a dedicated, trusted, isolated VM; do not expose cAdvisor publicly or copy this configuration to production.

## Prometheus

The full [Prometheus configuration](../prometheus/prometheus.yml) already includes this job. If using the initial or customized configuration, append the following job under the existing scrape_configs list:

```yaml
  - job_name: cadvisor
    static_configs:
      - targets: ["127.0.0.1:8083"]
```

Validate and recreate *only* Prometheus, preserving its volume:

```bash
cd ../prometheus
sudo docker compose config --quiet
sudo docker compose run --rm --no-deps --entrypoint promtool prometheus check config /etc/prometheus/prometheus.yml
sudo docker compose up -d --force-recreate prometheus
```

If an editor replaced the mounted file inode, run the check against the fresh mount after recreation as well. In Targets check `up{job="cadvisor"}` is 1.

## Basic PromQL

Inspect labels first; Docker container names appear as the name label on the supported setup. If labels are absent, inspect the raw /metrics output before adjusting the query.

| Metric / query | Meaning |
| --- | --- |
| `sum by(name)(rate(container_cpu_usage_seconds_total{job="cadvisor",name!=""}[1m]))` | CPU cores used (1 = one core) |
| `container_memory_working_set_bytes{job="cadvisor",name!=""} / 1024 / 1024` | Working set in MiB |
| `sum by(name)(rate(container_network_receive_bytes_total{job="cadvisor",name!=""}[1m]))` | Received bytes per second |
| `container_fs_usage_bytes{job="cadvisor",name!=""}` | Filesystem usage, when available for the storage driver |

Wait for at least several scrapes; compare with Docker stats (different sampling window and memory accounting can produce different values). In Grafana, add simple CPU and memory panels with legend `{{name}}`. No need to cover resource limits, throttling or Kubernetes in depth. Container-level resource metrics do not establish that the HTTP business operation succeeds.

Documentation: [cAdvisor Docker](https://github.com/google/cadvisor/blob/master/docs/running.md) and [Prometheus metrics](https://github.com/google/cadvisor/blob/master/docs/storage/prometheus.md).
OBSERVABILITY_ADDON_CADVISOR_README_MD

mkdir -p -- "$STAGE/mailpit"
cat > "$STAGE/mailpit/compose.yaml" <<'OBSERVABILITY_ADDON_MAILPIT_COMPOSE_YAML'
services:
  mailpit:
    image: axllent/mailpit:v1.27.4
    container_name: mailpit
    restart: unless-stopped
    ports:
      - "0.0.0.0:8025:8025"
      - "127.0.0.1:1025:1025"
    environment:
      MP_DATABASE: /data/mailpit.db
    volumes:
      - mailpit_data:/data

volumes:
  mailpit_data:
OBSERVABILITY_ADDON_MAILPIT_COMPOSE_YAML

mkdir -p -- "$STAGE/mailpit"
cat > "$STAGE/mailpit/README.md" <<'OBSERVABILITY_ADDON_MAILPIT_README_MD'
# Mailpit — Chapters 5 and 7

Mailpit captures test email locally and displays it in a web inbox. It is not a production mail relay and does not send messages to real recipients in this lab.

## Start

```bash
cd /opt/mailpit
sudo docker compose up -d
sudo docker compose ps
curl -fsS http://127.0.0.1:8025/ >/dev/null
```

Open http://VM_IP:8025 from the laptop. Both Kuma and Grafana run in host-network mode, so their SMTP host is 127.0.0.1:1025. SMTP is deliberately bound to loopback; the web UI is for the isolated private lab network only. No auth or TLS; never expose or use real addresses, secrets or production data.

## Send a test from Uptime Kuma

In Settings / Notifications (or the monitor's notification configuration), create an Email (SMTP) notification:

- Host: 127.0.0.1
- Port: 1025
- Security: no TLS or STARTTLS (lab only); username and password empty.
- From: kuma@lab.example
- To: student@lab.example

Send a test, inspect the received message in Mailpit, and attach the notification to the Checkout monitor. Stop checkout-demo in the Checkout Metrics Compose directory, wait for DOWN and the email, start it again, and observe recovery and its notification. The inbox accepts example addresses without external delivery.

## Grafana (Chapter 7)

See [Grafana SMTP setup](../grafana/README.md). Use the same Mailpit inbox; sender grafana@lab.example, receiver student@lab.example. A test email checks delivery, not alert rule evaluation.

Documentation: [Mailpit Docker](https://mailpit.axllent.org/docs/install/docker/), [Mailpit configuration](https://mailpit.axllent.org/docs/configuration/).
OBSERVABILITY_ADDON_MAILPIT_README_MD

mkdir -p -- "$STAGE/uptime-kuma"
cat > "$STAGE/uptime-kuma/compose.docker.yaml" <<'OBSERVABILITY_ADDON_UPTIME_KUMA_COMPOSE_DOCKER_YAML'
# Optional, dedicated lab VM only. A read-only socket mount does not restrict Docker API operations.
services:
  uptime-kuma:
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock:ro
OBSERVABILITY_ADDON_UPTIME_KUMA_COMPOSE_DOCKER_YAML

is_pristine_v1() {
  local rel=$1 target=$2 expected
  case "$rel" in
    observability-lab/README.md) expected=cb97a2ca6b30abb505cf77cbd8130d0d71b0091335f029152c5727876b3fd4d3 ;;
    observability-lab/labctl.sh) expected=e0c000f1d8c7e320c9d258dfbe49020c529359ef2ec645b12cf9e3eff12674e3 ;;
    *) return 1 ;;
  esac
  [[ -f "$target" && ! -L "$target" ]] &&
    [[ "$(sha256sum -- "$target" | cut -d ' ' -f1)" == "$expected" ]]
}

check_paths() {
  local rel target d
  for d in "${LAB_DIRS[@]}"; do
    target="$BASE_DIR/$d"
    if [[ -L "$target" || ( -e "$target" && ! -d "$target" ) ]]; then
      die "Unsafe or non-directory path: $target"
    fi
  done
  if (( ! ADD_KUMA )); then
    target="$BASE_DIR/checkout-metrics/logs"
    [[ ! -L "$target" && ( ! -e "$target" || -d "$target" ) ]] || die "Unsafe log directory: $target"
  fi
  local conflict=0
  while IFS= read -r -d '' rel; do
    rel=${rel#"$STAGE/"}
    target="$BASE_DIR/$rel"
    if [[ -L "$target" || ( -e "$target" && ! -f "$target" ) ]]; then
      printf '[CONFLICT] Not a regular file: %s\n' "$target" >&2
      conflict=1
    elif [[ -e "$target" ]] && ! cmp -s -- "$STAGE/$rel" "$target" && ! is_pristine_v1 "$rel" "$target"; then
      printf '[CONFLICT] Existing file differs; left unchanged: %s\n' "$target" >&2
      conflict=1
    fi
  done < <(find "$STAGE" -type f -print0)
  (( conflict == 0 )) || die "No generated files were installed. Back up or move conflicting files, or use the existing labctl.sh to manage your installed lab."
}

install_files() {
  local rel target d mode backup newfile
  mkdir -p -- "$BASE_DIR"
  for d in "${LAB_DIRS[@]}"; do
    mkdir -p -- "$BASE_DIR/$d"
  done
  if (( ! ADD_KUMA )); then mkdir -p -- "$BASE_DIR/checkout-metrics/logs"; fi
  while IFS= read -r -d '' rel; do
    rel=${rel#"$STAGE/"}
    target="$BASE_DIR/$rel"
    mode=0644
    [[ "$rel" == observability-lab/labctl.sh ]] && mode=0755
    if [[ -e "$target" ]]; then
      if cmp -s -- "$STAGE/$rel" "$target"; then
        printf '[KEEP] %s\n' "$target"
        continue
      fi
      # Re-check immediately before replacing known, unmodified v1 files.
      is_pristine_v1 "$rel" "$target" || die "File changed during setup: $target"
      backup=$(mktemp -- "$target.pre-kuma.XXXXXX")
      cp -p -- "$target" "$backup"
      newfile=$(mktemp -- "$target.new.XXXXXX")
      install -m "$mode" -- "$STAGE/$rel" "$newfile"
      mv -fT -- "$newfile" "$target"
      printf '[UPGRADE] %s (backup: %s)\n' "$target" "$backup"
      continue
    fi
    install -m "$mode" -- "$STAGE/$rel" "$target"
    printf '[NEW]  %s\n' "$target"
  done < <(find "$STAGE" -type f -print0 | sort -z)
}

install_docker_if_requested() {
  if command -v docker >/dev/null && docker compose version >/dev/null 2>&1; then
    say 'Docker Engine and Compose are already present; leaving them untouched.'
    return
  fi
  (( INSTALL_DOCKER )) || die 'Docker Engine or Compose v2 plugin is missing. Re-run with --install-docker (official Ubuntu packages) or install manually.'
  # Official Docker apt repository only; no curl|bash, daemon changes, or package removals.
  [[ -f /etc/os-release ]] || die 'Cannot identify Ubuntu.'
  # shellcheck disable=SC1091
  . /etc/os-release
  [[ "${ID:-}" == ubuntu ]] || die 'Automatic Docker installation supports Ubuntu only.'
  if ! command -v docker >/dev/null; then
    local package
    for package in docker.io docker-compose docker-compose-v2 podman-docker containerd runc; do
      if [[ "$(dpkg-query -W -f='${db:Status-Status}' "$package" 2>/dev/null || true)" == installed ]]; then
        die "Conflicting package '$package' is already installed. Resolve it yourself; it will not be removed automatically."
      fi
    done
  fi
  say 'Preparing the official Docker Ubuntu apt repository'
  apt-get update
  apt-get install -y ca-certificates curl
  install -m 0755 -d /etc/apt/keyrings
  if [[ ! -e /etc/apt/keyrings/docker.asc ]]; then
    curl -fsSL --retry 2 --connect-timeout 15 https://download.docker.com/linux/ubuntu/gpg \
      -o "$STAGE/docker.asc" ||
      die 'Cannot download the official Docker signing key. If blocked by your network, use your existing trusted mirror or install Docker manually.'
    install -m 0644 "$STAGE/docker.asc" /etc/apt/keyrings/docker.asc
    rm -f -- "$STAGE/docker.asc"
  fi
  if ! grep -Rqs 'download.docker.com/linux/ubuntu' /etc/apt/sources.list /etc/apt/sources.list.d 2>/dev/null; then
    [[ ! -e /etc/apt/sources.list.d/docker.sources ]] ||
      die 'docker.sources exists with different content; leaving it untouched.'
    local suite="${UBUNTU_CODENAME:-${VERSION_CODENAME:-}}"
    [[ -n "$suite" ]] || die 'Ubuntu codename unavailable.'
    cat > /etc/apt/sources.list.d/docker.sources <<APT
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: $suite
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
APT
  fi
  apt-get update
  if command -v docker >/dev/null; then
    apt-get install -y docker-compose-plugin
  else
    apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
  fi
  systemctl start docker
}

ensure_host_tools() {
  local missing=()
  command -v curl >/dev/null || missing+=(curl)
  command -v python3 >/dev/null || missing+=(python3)
  command -v sysctl >/dev/null || missing+=(procps)
  if (( ${#missing[@]} )); then
    command -v apt-get >/dev/null || die "Install these prerequisites manually: ${missing[*]}"
    say "Installing missing host prerequisites: ${missing[*]}"
    apt-get update
    apt-get install -y "${missing[@]}"
  fi
}

ensure_local_docker() {
  # Do not accidentally prepare/start a remote Docker context.
  [[ -z "${DOCKER_CONTEXT:-}" || "${DOCKER_CONTEXT:-}" == default ]] ||
    die 'DOCKER_CONTEXT selects another context. Use the local default context.'
  [[ -z "${DOCKER_HOST:-}" || "${DOCKER_HOST:-}" == unix:///var/run/docker.sock ]] ||
    die 'DOCKER_HOST is not the local system socket.'
  [[ "$(docker context show)" == default ]] ||
    die 'Select the local default Docker context before running this script.'
  if ! docker info >/dev/null 2>&1; then
    if command -v systemctl >/dev/null; then
      say 'Starting the installed Docker daemon'
      systemctl start docker
    fi
    docker info >/dev/null 2>&1 || die 'Docker daemon is unavailable.'
  fi
  docker compose version >/dev/null
  local options os
  options=$(docker info --format '{{json .SecurityOptions}}')
  os=$(docker info --format '{{.OperatingSystem}}')
  [[ "$options" != *rootless* && "$os" != *"Docker Desktop"* ]] ||
    die 'Use rootful native Linux Docker Engine for Node Exporter host monitoring.'
}

configure_elasticsearch_host() {
  local current conf=/etc/sysctl.d/90-observability-lab.conf
  current=$(sysctl -n vm.max_map_count)
  if (( current < 1048576 )); then
    if [[ -e "$conf" ]]; then
      grep -qx 'vm.max_map_count=1048576' "$conf" ||
        die "$conf already exists with different content; refusing to overwrite it."
    else
      [[ ! -L "$conf" ]] || die "Unexpected symlink: $conf"
      printf 'vm.max_map_count=1048576\n' > "$conf"
    fi
    sysctl -w vm.max_map_count=1048576
    say "Persisted recommended vm.max_map_count in $conf."
  else
    say "vm.max_map_count=$current already meets the requirement; no change."
  fi
}

ensure_network() {
  if docker network inspect observability >/dev/null 2>&1; then
    [[ "$(docker network inspect -f '{{.Driver}}' observability)" == bridge ]] ||
      die 'Existing observability network is not a bridge network.'
    say 'Using the existing observability bridge network.'
  else
    say 'Creating the shared observability bridge network'
    docker network create --label com.observability.bootcamp=true observability >/dev/null
  fi
}

warn_resources() {
  local mem_kb disk_kb
  mem_kb=$(awk '/^MemTotal:/ {print $2}' /proc/meminfo)
  disk_kb=$(df -Pk -- "$BASE_DIR" | awk 'END{print $4}')
  if (( mem_kb < 7 * 1024 * 1024 )); then
    printf '[WARN] Less than ~7 GiB RAM detected. Prefer starting separate chapters; 8–12 GB is recommended for the full lab.\n' >&2
  fi
  if (( disk_kb < 15 * 1024 * 1024 )); then
    printf '[WARN] Less than 15 GiB free under the lab path. Docker images and Elastic volumes also need storage; check Docker Root Dir.\n' >&2
  fi
}

LAB_DIRS=(prometheus node-exporter cadvisor mailpit uptime-kuma grafana elasticsearch kibana filebeat apm-server checkout-metrics checkout-logging apm-demo observability-lab observability-logs)
if (( ADD_KUMA )); then
  [[ -d "$BASE_DIR/observability-lab" && ! -L "$BASE_DIR/observability-lab" ]] ||
    die 'Existing lab not found. Run the full setup without --add-kuma first.'
  # This mode does not inspect, rewrite or create any unrelated lab projects.
  LAB_DIRS=(uptime-kuma observability-lab)
  # Existing installations may lack cAdvisor/Mailpit. Preserve the existing controller.
  rm -f -- "$STAGE/observability-lab/labctl.sh" "$STAGE/observability-lab/README.md"
  for project in "$STAGE"/*; do
    case "${project##*/}" in
      uptime-kuma|observability-lab) ;;
      *) rm -rf -- "$project" ;; # only our temporary staging directory
    esac
  done
  for rel in observability-lab/labctl.sh observability-lab/README.md; do
    target="$BASE_DIR/$rel"
    if [[ -e "$target" || -L "$target" ]]; then
      if [[ -L "$target" || ! -f "$target" ]] ||
         { ! cmp -s -- "$STAGE/$rel" "$target" && ! is_pristine_v1 "$rel" "$target"; }; then
        printf '[KEEP] Customized file unchanged: %s; use Docker Compose directly for Kuma.\n' "$target"
        rm -- "$STAGE/$rel"
      fi
    fi
  done
fi
check_paths
if (( ! FILES_ONLY )); then
  install_docker_if_requested
  ensure_host_tools
  ensure_local_docker
fi
say "Installing the independent lab projects below $BASE_DIR"
install_files
if (( FILES_ONLY )); then
  say "Files generated; Docker/apt/network/sysctl untouched. See $BASE_DIR/observability-lab/README.md"
  if (( ADD_KUMA )); then
    printf '  Start Kuma: cd %q && sudo docker compose up -d\n' "$BASE_DIR/uptime-kuma"
  fi
  exit 0
fi
# Filebeat's official config permission checks remain enabled.
owner=$(stat -c '%u' "$BASE_DIR/filebeat/filebeat.yml")
mode=$(stat -c '%a' "$BASE_DIR/filebeat/filebeat.yml")
[[ "$owner" == 0 && $(( 8#$mode & 022 )) == 0 ]] ||
  die 'filebeat.yml must be root-owned and not group/world writable. Fix its permissions before proceeding.'
configure_elasticsearch_host
ensure_network
warn_resources
CTL="$BASE_DIR/observability-lab/labctl.sh"
bash "$CTL" validate
if (( PULL )); then bash "$CTL" pull; fi
if (( START )); then bash "$CTL" up all; fi
if (( TEST )); then bash "$CTL" test all; fi

say 'Lab setup completed.'
printf '  Files: %s\n' "$BASE_DIR"
printf '  Guide: %s/observability-lab/README.md\n' "$BASE_DIR"
printf '  Preload images/apps: sudo %q pull\n' "$CTL"
printf '  Start chapter 5:    sudo %q up 5\n' "$CTL"
printf '  Start Kuma only:    sudo %q up kuma\n' "$CTL"
printf '  Start chapter 6:    sudo %q up 6\n' "$CTL"
printf '  Start chapter 8:    sudo %q up 8\n' "$CTL"
printf '  Start chapter 9:    sudo %q up 9\n' "$CTL"
printf '  Start all:          sudo %q up all\n' "$CTL"
printf '  Test all:           sudo %q test all\n' "$CTL"
printf '  Stop all safely:    sudo %q stop all\n' "$CTL"

