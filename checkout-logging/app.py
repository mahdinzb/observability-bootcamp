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
