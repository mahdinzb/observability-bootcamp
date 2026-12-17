# Manual lab setup

This guide uses only Docker Compose and a few Linux commands, **without running the setup script**. Each directory is independent and uses the same settings as the main course script.

## 1. Check your VM

Run all commands in this section on your private VM. The examples assume the repository is cloned to `/opt/observability-bootcamp`. Adjust the paths if your clone is elsewhere.

```bash
cd /opt/observability-bootcamp/manual
pwd
uname -s
sudo docker version
sudo docker compose version
sudo docker info --format '{{.OperatingSystem}} | {{json .SecurityOptions}}'
sudo docker context show
free -h
df -h
sudo docker info --format '{{.DockerRootDir}}'
```

Docker must be native Linux, rootful, and local. If Docker or Compose is missing, follow the [official Ubuntu installation guide](https://docs.docker.com/engine/install/ubuntu/). Install the required host utilities on Ubuntu:

```bash
sudo apt update
sudo apt install -y git curl python3 procps
```

## 2. Chapter-by-chapter startup order

You do not need Docker Compose before Chapter 5. For manual Linux monitoring, explore `top`, `free -h`, `df -h`, `ss -lntp`, and `uptime`. These commands show snapshots of the current state and typically do not provide the historical data available in Prometheus.

| Step | Directory | Prerequisite |
| --- | --- | --- |
| 1 | [prometheus](prometheus/) | Docker |
| 2 | [node-exporter](node-exporter/) | Prometheus for scraping |
| 3 | [cadvisor](cadvisor/) | Native Docker, host mounts |
| 4 | [checkout-metrics](checkout-metrics/) | Python base image |
| 5 | [mailpit](mailpit/) | Docker |
| 6 | [uptime-kuma](uptime-kuma/) | Checkout application and Mailpit |
| 7 | [grafana](grafana/) | Prometheus; optional SMTP for Chapter 7 |
| 8 | [elasticsearch](elasticsearch/) | Shared network and sysctl |
| 9 | [kibana](kibana/) | Running Elasticsearch |
| 10 | [checkout-logging](checkout-logging/) | Shared log directory |
| 11 | [filebeat](filebeat/) | Elasticsearch and log file |
| 12 | [apm-server](apm-server/) | Elasticsearch |
| 13 | [apm-demo](apm-demo/) | APM Server, shared network, and shared logs |

### Starting any tool

Run these commands in the directory for the relevant tool:

```bash
sudo docker compose config --quiet
sudo docker compose pull  # Only for tools with a prebuilt image
sudo docker compose up -d
sudo docker compose ps
sudo docker compose logs --tail=80
```

For sample applications, use `sudo docker compose up -d --build` instead of pulling. Use `sudo docker compose stop` to stop and `sudo docker compose start` to restart stopped containers. After changing Compose settings, apply them with `up -d`. Ctrl+C exits `logs -f` without stopping the container.

### Chapter 5

```bash
cd /opt/observability-bootcamp/manual/prometheus
sudo docker compose up -d
cd ../node-exporter
sudo docker compose up -d
cd ../cadvisor
sudo docker compose up -d
cd ../checkout-metrics
sudo docker compose up -d --build
cd ../mailpit
sudo docker compose up -d
cd ../uptime-kuma
sudo docker compose up -d
```

Once Prometheus is running, open Targets and wait for all four jobs to report UP. The full configuration already includes all four targets. To start with self-scraping like the instructor, use the initial configuration before first startup as described in the [Prometheus README](prometheus/), then add targets one at a time.

### Chapters 6 and 7

```bash
cd /opt/observability-bootcamp/manual/grafana
sudo docker compose up -d
```

Create the data source, dashboards, and alerts in the UI. SMTP uses Mailpit from Chapter 5; configure it when recording Chapter 7. The optional Kuma Docker socket overlay is documented in its own guide.

### Prerequisites specific to Chapters 8 and 9

Some containers use internal Docker DNS. The external bridge network `observability` connects Elasticsearch, Kibana, Filebeat, and APM. It must exist before Compose starts. Create it only once:

```bash
sudo docker network ls
sudo docker network inspect observability
# Only if the network does not exist:
sudo docker network create --driver bridge observability
```

If the network already exists, verify that its `Driver` is `bridge` and that it belongs to this lab. Do not delete another project's network.

```bash
cd /opt/observability-bootcamp/manual
mkdir -p observability-logs
sysctl -n vm.max_map_count
```

According to the [Elastic documentation](https://www.elastic.co/docs/deploy-manage/deploy/self-managed/install-elasticsearch-docker-prod), if the value is below 1048576, increase it on the dedicated VM. If you have an existing setting, inspect it first. To change it temporarily:

```bash
sudo sysctl -w vm.max_map_count=1048576
```

To persist the setting after reboot, only if there is no conflicting configuration:

```bash
echo 'vm.max_map_count=1048576' | sudo tee /etc/sysctl.d/90-observability-lab.conf
sudo sysctl --system
sysctl -n vm.max_map_count
```

This change applies to the Linux host, not inside a container. Do not lower the value if it is already higher.

### Chapter 8

```bash
cd /opt/observability-bootcamp/manual/elasticsearch
sudo docker compose up -d
curl -fsS 'http://127.0.0.1:9200/_cluster/health?wait_for_status=yellow&timeout=5s'
# Once Elasticsearch is ready:
cd ../kibana
sudo docker compose up -d
cd ../checkout-logging
sudo docker compose up -d --build
cd ../filebeat
sudo chown root:root filebeat.yml
sudo chmod 644 filebeat.yml
sudo docker compose up -d
```

Elasticsearch and Kibana may take several minutes to start. If curl fails on the first attempt, inspect the logs and try again. The Filebeat README explains its configuration and log collection path.

### Chapter 9

Elasticsearch, Kibana, and Filebeat must be running:

```bash
cd /opt/observability-bootcamp/manual/apm-server
sudo docker compose up -d
curl -i http://127.0.0.1:8200/
cd ../apm-demo
sudo docker compose up -d --build
curl -i http://127.0.0.1:8081/order/normal
```

With this order, trace and log data become available. This lab uses standalone APM Server version 9, not Fleet or Elastic Package Registry. [More details](apm-server/).

## 3. Access from your computer

Published services listen on `0.0.0.0` (all VM IPv4 interfaces). Connect directly to the VM address from your computer on a private, isolated network. On the VM:

```bash
ip -br -4 addr
```

In your laptop browser, open `http://VM_IP:9090` for Prometheus, `http://VM_IP:3000` for Grafana, `http://VM_IP:3001` for Kuma, and `http://VM_IP:5601` for Kibana. Replace VM_IP with the actual address. See the root README for the [complete port table](../README.md).

**Security:** Elasticsearch and APM are unauthenticated, and other tools may expose host information. Restrict the network to trusted hosts and clients; do not use router port forwarding, public IP addresses, or untrusted shared networks. For Docker-published ports, enforce access restrictions at the network level or with appropriate Docker firewall rules. See the [Docker documentation](https://docs.docker.com/engine/network/port-publishing/).

### Optional loopback-only mode

If you cannot isolate the network, before startup change the listener addresses for host-network services (Prometheus, Node Exporter, Grafana, and Kuma) and the `ports` entries in the other published Compose files (including cAdvisor and Mailpit UI; SMTP already uses loopback) from `0.0.0.0` to `127.0.0.1`. Do not change the listener inside the APM Server container or internal connections. Then create a tunnel from your laptop, replacing the username and IP:

```bash
ssh -N \
  -L 9090:127.0.0.1:9090 \
  -L 9100:127.0.0.1:9100 \
  -L 3000:127.0.0.1:3000 \
  -L 3001:127.0.0.1:3001 \
  -L 5601:127.0.0.1:5601 \
  -L 9200:127.0.0.1:9200 \
  -L 8200:127.0.0.1:8200 \
  -L 8080:127.0.0.1:8080 \
  -L 8081:127.0.0.1:8081 \
  -L 8082:127.0.0.1:8082 \
  -L 8083:127.0.0.1:8083 \
  -L 8025:127.0.0.1:8025 \
  SSH_USER@VM_IP
```

In tunnel mode, open `http://localhost:3000` for Grafana, `http://localhost:9090` for Prometheus, and the equivalent localhost addresses for other services. If a local port is in use, change the left-hand port. Ctrl+C closes the tunnel without stopping the VM services.

### Migrating an existing scripted installation

If tools are already installed under `/opt/<tool>`, pulling repository updates does not automatically change their files. Example for Prometheus:

```bash
cd /opt/prometheus
sudo cp -n compose.yaml compose.yaml.pre-lan.bak
sudoedit compose.yaml # Change only --web.listen-address=0.0.0.0:9090
sudo docker compose config --quiet
sudo docker compose up -d # Only if you intend to run this tool
```

Repeat this process by comparing the new Compose file for each tool under `manual/`. Do not overwrite active files, SMTP settings, prometheus.yml, configurations, or existing volumes. For a manual installation, pull the repository changes and run `docker compose up -d` for the relevant tool. Internal scrape targets, data sources, monitors, and VM curl commands still use loopback addresses.

### Add cAdvisor and Mailpit to an existing installation

For the existing manual clone, run git pull, then start each new tool with its Compose file. Recreate Prometheus after checking the new or merged scrape config with promtool. Do not reset custom config. For an existing scripted /opt installation, copy only the new cadvisor and mailpit directories and the optional Kuma overlay; back up and merge the cAdvisor scrape job and review the new SMTP example. Use the existing Compose directories or manually update the helper after backing it up. Avoid re-running the full installer over modified files. Docker socket access is optional and powerful, and cAdvisor needs privileged access: use a dedicated isolated VM only.

## 4. General troubleshooting

- `sudo docker compose config --quiet`: validate syntax and interpolation without starting containers.
- `sudo docker compose ps -a`: inspect status, restarts, and ports.
- `sudo docker compose logs --tail=100`: investigate startup errors.
- `sudo ss -lntp`: check occupied ports.
- `sudo docker stats --no-stream` and `sudo docker system df`: inspect Docker memory and disk usage.
- 403/404 errors during pulls: check the registry, repository, tag, and internet or mirror access. Elastic images use `docker.elastic.co` directly. A Docker Hub mirror does not necessarily cover the Elastic registry.
- `container name already in use`: the automated setup or another project may have created a container with the same name. Check ownership with `docker inspect CONTAINER`; do not delete it blindly.
- `permission denied`: use sudo on the VM; the Filebeat config must be owned by root and not writable by the group or others.
- `network observability declared as external, but could not be found`: complete the network creation step.
- `curl: (7)`: check service readiness, ports, VM IP, network/firewall access, and the SSH tunnel if used. On Windows, try `Test-NetConnection VM_IP -Port 9090`.
- If memory is limited, stop tools from previous chapters; the logging stack must stay running for Chapter 9.

## 5. Optional helper

[labctl.sh](observability-lab/labctl.sh) is the same control utility used by the main script and resolves relative paths within this directory structure. **It is not required for manual setup.** After preparing the host, test the data flow with `sudo bash observability-lab/labctl.sh test 5`, or use `test 8` or `test 9`. See the [helper guide](observability-lab/).

To stop all containers belonging to this project without deleting data, and only if you started this manual installation, run `sudo bash observability-lab/labctl.sh stop all`. Alternatively, run `docker compose stop` manually for each tool in reverse startup order.
