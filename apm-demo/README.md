# APM Demo — Chapter 9

This educational Python/Flask application contains two services, Order API and Payment API, which communicate over HTTP. Instrumentation is already included in app.py so the course focuses on reading traces rather than programming agents.

## Files and topology

- `Dockerfile`: Python 3.12-slim, installs requirements, and runs app.py.
- `requirements.txt`: Flask, requests, and Elastic APM Python Agent at the pinned versions in requirements.txt.
- `app.py`: behavior based on SERVICE_ROLE; generates logs, transactions, spans, and calls the second service.
- `compose.yaml`: two containers with one build context, separate service names, and the observability network.

Order is available on VM port 8081. Payment has no host port and is reachable from Order at `payment-api:8080`. Both send data to APM Server at `apm-server:8200` and write logs into the shared directory `../observability-logs`.

## Start the application

Start [APM Server](../apm-server/) and the logging stack first. Building requires access to the Python image registry and PyPI.

```bash
cd /opt/observability-bootcamp/apm-demo
mkdir -p ../observability-logs
sudo docker compose config --quiet
sudo docker compose up -d --build
sudo docker compose ps
curl -i http://127.0.0.1:8081/health
```

`ELASTIC_APM_TRANSACTION_SAMPLE_RATE=1.0` captures every synthetic request in this lab; real workloads require an appropriate sampling strategy. Central configuration, request body capture, and header capture are disabled in the Dockerfile. Never include real user information in traces or logs.

If pip times out during build, follow [network troubleshooting](../NETWORK.md). For an approved mirror, use `docker compose build --build-arg PIP_INDEX_URL=https://mirror-pypi.runflare.com/simple` followed by `docker compose up -d`. The default remains official PyPI.

## Test requests

```bash
curl -i http://127.0.0.1:8081/order/normal
curl -i http://127.0.0.1:8081/order/slow
curl -i http://127.0.0.1:8081/order/fail
```

| Path | Expected HTTP status | Description |
| --- | --- | --- |
| /health | 200 | Order readiness |
| /order/normal | 200 | Successful Order → Payment call |
| /order/slow | 200 | Synthetic delay of about 1.9 seconds in Payment |
| /order/fail | 502 | Payment deliberately returns 500, which Order returns as 502 |

The Order response contains a `trace_id`. Save it and follow the trace in Kibana APM. A request across services is a trace; a service-level operation is a transaction; smaller operations such as an HTTP call or simulated payment are spans. Context propagation links the Order and Payment requests in the same trace.

## Explore in Kibana

The Flask route template groups normal, slow and fail requests as GET /order/<mode>. Select a sample by actual URL, duration or failed status rather than expecting three transaction names. The slow Payment span is nested inside the Order HTTP span; do not sum nested durations. For three requests with exactly one failure the observed failed rate is about 33%, subject to time range and other traffic.

1. Under Services, find order-api and payment-api. If the list is empty, repeat a few requests and wait for ingestion.
2. Open order-api → Transactions and select a slow or failed request.
3. Read the waterfall. Total Order duration is not the simple sum of all spans, since spans can be nested or overlap.
4. Separate the Payment delay from time spent in Order itself.
5. Inspect the Payment 500 error and the Order 502 response.
6. Filter by trace ID in Discover using the `filebeat-*` data view:

```text
trace.id: "REPLACE_WITH_TRACE_ID"
```

The following files can be searched for the same trace ID to correlate logs:

```bash
sudo tail -n 10 ../observability-logs/order-api.ndjson
sudo tail -n 10 ../observability-logs/payment-api.ndjson
sudo docker compose logs --tail=80 order-api payment-api
```

For the end-to-end check, use the three requests above, verify both service names in APM, and search the same trace ID in Discover. Confirm at least one matching log from each service.

## Troubleshooting

- Build failure: check the Python base image pull, PyPI connectivity, disk space, and dependency logs.
- Order returns 502 in normal mode: inspect Payment status, DNS on the observability network, and payment-api logs.
- Empty trace ID or missing trace: inspect agent/APM Server logs, service name and configuration, Elasticsearch health, and time range.
- APM data exists but log correlation is empty: check Filebeat, file mounts, data view, trace ID, and time range.
- `sudo docker compose stop` stops both services while preserving log files and Elasticsearch data.

Documentation: [Elastic APM Python Agent](https://www.elastic.co/docs/reference/apm/agents/python)

## Access from your laptop

On an isolated private network, use `http://VM_IP:8081/health`. Curl commands inside the VM still use loopback addresses. See the [network guide](../README.md).
