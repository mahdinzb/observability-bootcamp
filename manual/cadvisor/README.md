# cAdvisor — Chapter 5

Node Exporter reports Linux host resources. cAdvisor exposes CPU, memory, filesystem and network metrics for containers, letting Prometheus retain their history and Grafana visualize usage.

## Start

On the isolated Linux Docker VM (native, rootful Docker; default Docker data root and /dev/kmsg):

```bash
cd /opt/observability-bootcamp/manual/cadvisor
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
