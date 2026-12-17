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
