# Checkout Logging — Chapter 8

A separate instance of the Checkout application from the metrics chapter, using port 8080 and a log file shared with Filebeat. This keeps the data for the two chapters separate for learning purposes.

## Start the application

```bash
cd /opt/observability-bootcamp/manual/checkout-logging
mkdir -p ../observability-logs
sudo docker compose config --quiet
sudo docker compose up -d --build
curl -i http://127.0.0.1:8080/health
```

The directory `../observability-logs` is mounted at `/logs` in the container. `app.py` writes every event to stdout and `/logs/demo.ndjson`. In NDJSON, each line is an independent, parseable JSON object. All logs are synthetic.

```bash
curl -i http://127.0.0.1:8080/checkout
curl -i http://127.0.0.1:8080/checkout/fail
curl -i http://127.0.0.1:8080/checkout/slow
sudo docker compose logs --tail=50
sudo ls -l ../observability-logs
sudo tail -n 10 ../observability-logs/demo.ndjson
```

Important log fields:
- `event_time`: event timestamp in UTC; Filebeat converts it to @timestamp.
- `log.level`: info, warn, error.
- `service.name`: checkout-demo.
- `event.action`: request_received, payment_timeout, or request_completed.
- `http.request.id`: identifier that correlates events from one request; different from a trace ID.
- `http.response.status_code`: 200 or 503 in the examples.
- `message`: human-readable description.

## Exercise

Inspect the response headers from a failed request. Expect status 503 and copy the `X-Request-ID`. After starting Filebeat, search for the same request ID in Kibana Discover.

```bash
for i in {1..10}; do curl -fsS http://127.0.0.1:8080/checkout >/dev/null; done
curl -i http://127.0.0.1:8080/checkout/fail
```

If logs appear in stdout but the file is absent, check the bind mount, `LOG_DIR`, and file permissions. Stopping the container does not delete the files. This educational application does not rotate logs; monitor file growth during long sessions. Do not commit runtime files to Git.

Next step: [Filebeat](../filebeat/).

## Access from your laptop

On an isolated private network, use `http://VM_IP:8080/health`. Curl commands inside the VM still use loopback addresses. See the [network guide](../README.md).
