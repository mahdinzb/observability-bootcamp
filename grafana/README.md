# Grafana — Chapters 6 and 7

Grafana queries data sources, visualizes data, builds dashboards, and manages alerts. In this course, Prometheus stores metrics, while Grafana provides an interface for exploring and analyzing them.

## Startup and data source (Chapter 6)

```bash
cd /opt/observability-bootcamp/grafana
sudo docker compose config --quiet
sudo docker compose pull
sudo docker compose up -d
curl -fsS http://127.0.0.1:3000/api/health
```

The image is `grafana/grafana:13.4.0-ubuntu`. It uses host networking and sets `GF_SERVER_HTTP_ADDR` to `0.0.0.0`. The `grafana_data` volume stores dashboards, data sources, and alert rules.

Open `http://VM_IP:3000` from your laptop on the private network. The default login for a fresh installation is admin/admin; change the password immediately. If reusing an existing volume, use the existing password.

1. Go to Connections → Data sources, select Add data source, and choose Prometheus.
2. Set the URL to `http://127.0.0.1:9090`. Grafana uses host networking, so it can reach Prometheus on the VM.
3. Set the scrape interval to 15s to match Prometheus. Select Save & test.
4. In Explore, run the query `up`. It should be 1 for each reachable target.
5. For a CPU/RAM/Disk dashboard, go to Dashboards → New → Import and use the public Node Exporter Full dashboard (ID 1860, if accessible); select the data source and job/instance. If the external dashboard is unavailable, create the panels yourself.

### Units and container dashboard

Explore `node_memory_MemAvailable_bytes`. A value shown as Bil is a generic billion count of bytes. The raw sample is in bytes. Use Standard options → Unit → Data → Bytes (IEC) for automatic KiB/MiB/GiB; alternatively divide by 1024^3 for a GiB numeric query and select GiB. Never apply both conversions. A GB is 10^9 bytes; a GiB is 2^30 bytes.

For container panels, see [cAdvisor](../cadvisor/). CPU rate is cores; aggregate by name and set units accordingly. Memory working set is bytes; use Bytes (IEC). Compare with Node Exporter and docker stats.

### Application dashboard / Four Golden Signals

Go to Dashboards → New dashboard → Add visualization, select Prometheus, and build each panel using the queries below. Start [Checkout Metrics](../checkout-metrics/) and generate traffic first.

| Panel title | Query | Unit |
| --- | --- | --- |
| Requests per second | `sum(rate(checkout_requests_total[$__rate_interval]))` | req/s |
| Errors per second | `sum(rate(checkout_requests_total{status=~"5.."}[$__rate_interval]))` | req/s |
| Error percentage | `100 * sum(rate(checkout_requests_total{status=~"5.."}[$__rate_interval])) / sum(rate(checkout_requests_total[$__rate_interval]))` | Percent (0–100) |
| p95 Latency | `histogram_quantile(0.95,sum by(le)(rate(checkout_request_duration_seconds_bucket[$__rate_interval])))` | seconds |
| Worker Saturation | `100 * checkout_workers_busy / checkout_worker_capacity` | Percent (0–100) |
| Queue | `checkout_queue_waiting` | count |

When there are no requests, Error percentage may return NaN or No data; do not replace missing data with zero without justification. Set the dashboard time range to Last 15 minutes and refresh to about 15s–30s. For dashboards, `$__rate_interval` is selected based on the scrape and display intervals; use a fixed window such as `[5m]` in alerts.

CPU/RAM queries for the infrastructure dashboard are in [Prometheus](../prometheus/). Configure panel types (Time series or Gauge), units, legends, and thresholds correctly. For an instance variable, go to Dashboard settings → Variables and create a Prometheus query variable, for example `label_values(up{job="node"}, instance)`. Use `instance=~"$instance"` in queries.

## Chapter 7 — Alerting and email

### 1. SMTP (optional)

Reuse [Mailpit](../mailpit/) from Chapter 5. The example is ready for the isolated lab (SMTP 127.0.0.1:1025, no authentication or TLS). `compose.smtp.yaml` merges with the main Compose file:

```bash
cd /opt/observability-bootcamp/grafana
# Do not overwrite the file if it already exists.
[ -e .env.smtp ] || sudo install -m 600 .env.smtp.example .env.smtp
# Review .env.smtp privately; never print real credentials.
sudo docker compose -f compose.yaml -f compose.smtp.yaml config --quiet
sudo docker compose -f compose.yaml -f compose.smtp.yaml up -d
```

For a new lab, use the example unchanged. If an existing .env.smtp uses a real provider, back it up and deliberately switch to the lab example without displaying credentials. In Alerting → Contact points, add Email with recipient student@lab.example and send a test. Open http://VM_IP:8025 and inspect the captured message. Mailpit does not send actual email. Production requires a real provider, authentication and TLS; the lab settings are not suitable for production. The .env.smtp file is gitignored.

After enabling the overlay, use both Compose files for up/recreate commands. Running `docker compose up -d` again with only the main file may remove SMTP settings.

### 2. Create a simple CPU alert rule

In Alerting → Alert rules → New alert rule:

- Query Prometheus: `100 * (1 - avg by(instance)(rate(node_cpu_seconds_total{mode="idle"}[5m])))`
- If the query returns a range, use Reduce (such as Last) and a threshold above 80, or use the UI's simple query/condition.
- Choose an evaluation interval such as 30s–1m and a pending period such as 2m. For a controlled exercise, temporarily adjust the threshold to match current values and restore it afterward.
- Configure a folder and evaluation group, contact point or notification policy, and a label such as `severity=warning`.
- Summary: CPU usage on a specified instance is too high. Description: include the value, threshold, hostname, duration, and suggested investigation.

### 3. Create an application alert

Query for error percentage, only when requests exist:

```promql
(
  100 * sum(rate(checkout_requests_total{status=~"5.."}[5m]))
      / sum(rate(checkout_requests_total[5m]))
)
and (sum(rate(checkout_requests_total[5m])) > 0)
```

For this exercise, use a threshold above 20% and a 1m pending period, for example. Generate errors with `/checkout/fail` requests as described in the application's README. A 5m window requires enough data for a short exercise. Restore the rule or threshold to normal after testing. Configure Error/No data policies and their notifications separately; do not automatically assume an empty query means healthy or failed.

Observe the transitions Normal → Pending → Firing/Alerting → Normal/Resolved in the UI. An actionable alert should identify what is wrong, who should investigate, and the next step. A successful notification test does not prove that the rule evaluates correctly, and a firing rule does not guarantee email delivery. Test both separately.

## Troubleshooting and maintenance

- Data source failure: curl Prometheus from the VM; check port 9090 and Prometheus health.
- No data: check the time range, job, instance, metric name, and targets.
- Slow queries: start by reducing the time range, aggregation scope, or number of series.
- SMTP failure: check `sudo docker compose logs --tail=100 grafana`, TLS/port, From address, credentials, and policies. Do not share secrets in public output.
- `sudo docker compose stop` does not delete persistent data.

Documentation: [Grafana Docker](https://grafana.com/docs/grafana/latest/setup-grafana/installation/docker/) · [Prometheus Data Source](https://grafana.com/docs/grafana/latest/datasources/prometheus/) · [Alerting](https://grafana.com/docs/grafana/latest/alerting/) · [Email contact point](https://grafana.com/docs/grafana/latest/alerting/configure-notifications/manage-contact-points/integrations/configure-email/)

> Replace `VM_IP` with the VM's private IPv4 address. Run only on an isolated lab network. See the [access and loopback guide](../README.md).

## Container resource panels

After cAdvisor is UP, create two simple Time series panels using the queries in the [cAdvisor guide](../cadvisor/). CPU uses cores, memory uses MiB; use the container name as the legend. Compare briefly with docker stats and the host-level Node Exporter dashboard.
