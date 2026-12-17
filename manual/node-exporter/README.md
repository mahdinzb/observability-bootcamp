# Node Exporter — Chapter 5

Node Exporter exposes Linux host metrics (CPU, RAM, disk, network, and more) in Prometheus format. The exporter itself does not store historical data or provide dashboards.

## Startup

```bash
cd /opt/observability-bootcamp/manual/node-exporter
sudo docker compose config --quiet
sudo docker compose pull
sudo docker compose up -d
sudo docker compose ps
curl -fsS http://127.0.0.1:9100/metrics | head -30
curl -fsS http://127.0.0.1:9100/metrics | grep '^node_memory_MemAvailable_bytes'
```

## Compose configuration

- Image: `prom/node-exporter:v1.13.1`.
- `network_mode: host`: accesses the VM network and listens on `0.0.0.0:9100`. From your laptop, use `http://VM_IP:9100/metrics`.
- `pid: host`: uses the host process namespace for host data collection.
- `/:/host:ro,rslave`: mounts the host filesystem read-only at /host; rslave propagates host submount changes into the container.
- `--path.rootfs=/host`: tells the exporter where the host root filesystem is accessible.
- This setup is for native Docker Engine on a Linux VM, not rootless Docker or Docker Desktop. Do not grant such access to untrusted containers.

## Connect to Prometheus

The following job must exist in `../prometheus/prometheus.yml` (it is included in the full configuration):

```yaml
  - job_name: node
    static_configs:
      - targets: ["127.0.0.1:9100"]
```

In the Prometheus UI, `up{job="node"}` should be 1. Example metrics:

- `node_cpu_seconds_total`: counter of CPU time in seconds per mode and CPU.
- `node_memory_MemAvailable_bytes`: gauge of available memory (not just free memory).
- `node_filesystem_avail_bytes`: available filesystem capacity; check the filesystem type and mount point when analyzing it.
- `node_network_receive_bytes_total`: counter of received bytes; its rate is bytes per second.

## Observe an outage and recovery

Only in this lab, run `sudo docker compose stop`. Observe the job status after one or more scrapes. Restart it with `sudo docker compose start` and confirm it returns to UP. Prometheus stores its history separately; stopping the exporter does not delete historical metrics.

If a target is DOWN, check logs, port 9100, the listener, and the target address configured in Prometheus.

Documentation: [node_exporter](https://github.com/prometheus/node_exporter#docker)

> Replace `VM_IP` with the VM's private IPv4 address. Run only on an isolated lab network. See the [access and loopback guide](../README.md).
