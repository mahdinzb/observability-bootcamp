# Prometheus — Chapter 5

Prometheus periodically pulls metrics, stores them with timestamps and labels, and makes them available through PromQL.

## Files

- `compose.yaml`: image `prom/prometheus:v3.13.7`, port 9090, seven-day retention.
- `prometheus.initial.yml`: self-scraping only, for the first learning step.
- `prometheus.yml`: full configuration with four jobs: `prometheus`, `node`, `checkout`, and `cadvisor`.

`network_mode: host` provides simple access to Node Exporter and Checkout through the host's loopback interface. A `ports` section is not needed in host networking. Prometheus listens on `0.0.0.0:9090` so both loopback and the VM's private network can reach it. The configuration is mounted read-only and the `prometheus_data` volume stores historical metrics.

## Startup

From this tool's directory:

```bash
cd /opt/observability-bootcamp/manual/prometheus
sudo docker compose config --quiet
sudo docker compose pull
sudo docker compose up -d
sudo docker compose ps
curl -fsS http://127.0.0.1:9090/-/ready
sudo docker compose exec -T prometheus promtool check config /etc/prometheus/prometheus.yml
```

To begin with self-scraping only, back up the full configuration before the first start. If you have previously modified the file, use a new backup name:

```bash
cp -n prometheus.yml prometheus.full.yml.bak
cp prometheus.initial.yml prometheus.yml
sudo docker compose up -d
```

As [Node Exporter](../node-exporter/), [cAdvisor](../cadvisor/), and [Checkout Metrics](../checkout-metrics/) are started, append the following jobs to the same `scrape_configs` list (or restore the backed-up full configuration after comparing it):

```yaml
  - job_name: node
    static_configs:
      - targets: ["127.0.0.1:9100"]
  - job_name: checkout
    static_configs:
      - targets: ["127.0.0.1:8082"]
  - job_name: cadvisor
    static_configs:
      - targets: ["127.0.0.1:8083"]
```

`scrape_interval: 15s` sets how often Prometheus collects samples. `job_name` identifies a target group, and `static_configs` defines the list of targets. The default scrape path is `/metrics`. Pay close attention to YAML indentation.

```bash
sudo docker compose run --rm --no-deps --entrypoint promtool prometheus check config /etc/prometheus/prometheus.yml
sudo docker compose up -d --force-recreate prometheus
```

A controlled container recreation ensures the updated file is visible even if the editor saved it with a new inode. The historical data volume is preserved. In production, choose a reload method appropriate to your architecture.

## Verify in the UI

Open `http://VM_IP:9090` from your laptop on the private network and check target status under Targets. Jobs whose tools have not started yet appear DOWN. Once each target runs and one or more scrapes complete, it should become UP.

```promql
up
up{job="node"}
node_memory_MemAvailable_bytes
rate(node_cpu_seconds_total{mode="idle"}[5m])
```

## Basic PromQL exercises

| Goal | Query |
| --- | --- |
| CPU usage (percentage per instance) | `100 * (1 - avg by(instance)(rate(node_cpu_seconds_total{mode="idle"}[5m])))` |
| RAM usage (percentage) | `100 * (1 - node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes)` |
| Requests per second | `sum(rate(checkout_requests_total[5m]))` |
| Errors over five minutes (approximate) | `sum(increase(checkout_requests_total{status=~"5.."}[5m]))` |
| p95 response duration (seconds) | `histogram_quantile(0.95,sum by(le)(rate(checkout_request_duration_seconds_bucket[5m])))` |
| Busy worker slots | `checkout_workers_busy` |
| Waiting requests | `checkout_queue_waiting` |

Generate traffic first and wait for several scrapes. A counter generally increases (it can reset on restart); a gauge can rise or fall; a histogram stores observations in buckets. `rate` gives the per-second rate and `increase` estimates growth over the range. p95 is estimated from buckets, not the maximum. Avoid labels with unbounded values such as request IDs; high cardinality increases CPU, RAM, and storage costs.

## Troubleshooting and maintenance

- Targets DOWN: curl the same target address from the host. `up=0` means the scrape failed, not necessarily that the entire system is down.
- Missing data: check metric name, labels, time range, and `up`. No data is not the same as zero.
- Startup errors after a YAML change: inspect `promtool` output and logs.
- `--storage.tsdb.retention.time=7d` sets time-based retention. Calculate disk capacity and retention separately for production.
- `sudo docker compose stop` stops the service; historical data remains in the volume.

Documentation: [Installation](https://prometheus.io/docs/prometheus/latest/installation/) · [Configuration](https://prometheus.io/docs/prometheus/latest/configuration/configuration/) · [PromQL functions](https://prometheus.io/docs/prometheus/latest/querying/functions/)

> Replace `VM_IP` with the VM's private IPv4 address. Run only on an isolated lab network. See the [access and loopback guide](../README.md).
