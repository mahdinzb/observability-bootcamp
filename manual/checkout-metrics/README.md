# Checkout Metrics — Chapters 5, 6, and 7

This small Python application simulates an online store checkout request without a database or external Python dependencies. It can generate successful, slow, failed, and queued requests. The repository includes `app.py`, the Dockerfile, and Compose configuration.

## Start the application

```bash
cd /opt/observability-bootcamp/manual/checkout-metrics
sudo docker compose config --quiet
sudo docker compose up -d --build
sudo docker compose ps
curl -i http://127.0.0.1:8082/health
```

VM port 8082 maps to container port 8080. The Compose service is named `checkout-demo`, and the container is named `checkout-metrics`. This instance writes logs to `./logs/demo.ndjson`, separate from the logging chapter. Paths are relative. If Docker creates the logs directory, check file permissions for your host user.

## API and expected responses

| Path | Expected response | Purpose |
| --- | --- | --- |
| /health | 200 | Health check (not counted in Checkout metrics) |
| /checkout | 200, about 0.05s | Successful request |
| /checkout/slow | 200, about 2s plus queue wait | Latency |
| /checkout/fail | 503 | Synthetic payment failure |
| /metrics | 200, Prometheus text format | Metrics collection |

```bash
curl -i http://127.0.0.1:8082/checkout
curl -i http://127.0.0.1:8082/checkout/fail
curl -i http://127.0.0.1:8082/checkout/slow
curl -fsS http://127.0.0.1:8082/metrics
```

The app has four worker slots; additional concurrent requests enter the queue. These durations are artificial delays, not a real SLA. A request ID is returned in the `X-Request-ID` header but is deliberately not a metric label.

## Generate data for the Golden Signals

```bash
for i in {1..15}; do
  curl -fsS http://127.0.0.1:8082/checkout >/dev/null
  curl -sS -o /dev/null http://127.0.0.1:8082/checkout/fail
  sleep 1
done
# Only in the lab VM: approximately 40 seconds of controlled load
seq 1 80 | xargs -P 8 -I{} curl -fsS --max-time 20 -o /dev/null http://127.0.0.1:8082/checkout/slow
```

| Golden Signal | Metric / Query |
| --- | --- |
| Traffic | `sum(rate(checkout_requests_total[5m]))` |
| Errors | `sum(rate(checkout_requests_total{status=~"5.."}[5m]))` |
| Latency | `histogram_quantile(0.95,sum by(le)(rate(checkout_request_duration_seconds_bucket[5m])))` |
| Saturation | `100 * checkout_workers_busy / checkout_worker_capacity` and `checkout_queue_waiting` |

Calculate the error percentage by dividing the 5xx request rate by the total request rate. If the total rate is zero, the percentage is undefined; include a minimum traffic condition. See [Grafana](../grafana/) for the full query.

Metrics live in application memory and reset on restart; Prometheus retains previous scraped history. A successful `/health` does not guarantee that the Checkout path works. Explore this distinction in Kuma and the incident exercise.

## Common issues

- If `up{job="checkout"}` is zero, check readiness and the address on port 8082 using curl.
- If a graph is flat, generate traffic and extend the time range; the scrape interval is 15s.
- Inspect logs with `sudo docker compose logs --tail=80` or `sudo tail -n 10 logs/demo.ndjson`.
- Stop with `sudo docker compose stop`.

## Access from your laptop

On an isolated private network, use `http://VM_IP:8082/health`. Curl commands inside the VM still use loopback addresses. See the [network guide](../README.md).
