# Observability Bootcamp

A hands-on lab for the 20-hour Observability course, designed for interns and junior DevOps/SRE engineers.

In this project, you monitor a simple online store, explore metrics, create dashboards and alerts, collect logs, and trace a request across two services. All data is synthetic, and all tools run with Docker Compose.

## One setup path

The instructor and students use exactly the same files and commands. Each tool lives directly under the repository root, for example `/opt/observability-bootcamp/prometheus`. There is no installer, lab control script, or separate manual directory. Read this guide before starting containers.

```bash
sudo mkdir -p /opt/observability-bootcamp
sudo chown "$(id -u):$(id -g)" /opt/observability-bootcamp
git clone https://github.com/mahdinzb/observability-bootcamp.git /opt/observability-bootcamp
cd /opt/observability-bootcamp
```

These commands are for a new empty directory. If you already cloned the repository under the previous layout, follow [MIGRATION.md](MIGRATION.md) before pulling. Do not delete running containers, local configuration or volumes.

**Requirements:** a dedicated private Ubuntu VM, native rootful local Docker Engine and Compose v2, SSH, Git, curl, Python 3 and registry access. Start with 4 vCPUs, 8 GB RAM and 20 GB free disk; 12 GB RAM and more storage are preferable if running Elastic alongside the metrics stack. This is sizing guidance, not a guarantee. Elasticsearch/APM security is disabled for this isolated lab. Never expose ports to the Internet or an untrusted network.

## Learning path

| Chapter | Topic | Hands-on guide |
| --- | --- | --- |
| 1–4 | Monitoring and Observability, three pillars, Golden Signals, and tool architecture | Study the concepts and inspect Linux manually; no need to start the full stack yet |
| 5 | Prometheus, host/container/application metrics, Uptime Kuma and notifications | [Prometheus](prometheus/), [Node Exporter](node-exporter/), [cAdvisor](cadvisor/), [Checkout Metrics](checkout-metrics/), [Uptime Kuma](uptime-kuma/), [Mailpit](mailpit/) |
| 6 | Grafana, data sources, dashboards | [Grafana](grafana/) |
| 7 | Infrastructure and application alerts, email | [Grafana: Alerting](grafana/) |
| 8 | Centralized logging, analysis, and retention | [Elasticsearch](elasticsearch/), [Kibana](kibana/), [Checkout Logging](checkout-logging/), [Filebeat](filebeat/) |
| 9 | APM and distributed tracing | [APM Server](apm-server/), [APM Demo](apm-demo/) |
| 10 | Incident management and troubleshooting | [Final exercise](incident/) |

## Architecture

```mermaid
flowchart LR
  N[Node Exporter :9100] -->|scrape| P[Prometheus :9090]
  C[cAdvisor :8083] -->|scrape| P
  CM[Checkout Metrics :8082] -->|scrape| P
  P --> G[Grafana :3000]
  K[Uptime Kuma :3001] -->|HTTP check| CM
  K -->|SMTP| M[Mailpit :8025]
  G -->|SMTP| M
  CL[Checkout Logging :8080] --> L[Shared NDJSON logs]
  O[Order API :8081] --> PA[Payment API internal]
  O --> L
  PA --> L
  O --> A[APM Server :8200]
  PA --> A
  L --> F[Filebeat]
  F --> E[Elasticsearch :9200]
  A --> E
  E --> KB[Kibana :5601]
```

The metrics arrows show the direction of data flow. In practice, Prometheus pulls data from targets, and Grafana queries Prometheus. For logging, Filebeat reads files and writes events to Elasticsearch. For tracing, agents send data to APM Server.

## Ports and access

Connect directly from your laptop to the VM's private IP address; an SSH tunnel is not required. Run `ip -br -4 addr` on the VM and replace `VM_IP` in the table with the actual address. Curl commands run inside the VM still use `127.0.0.1`. See [network access](#network-access) for loopback-only access and security guidance.

| Tool | Address from your laptop on the private network |
| --- | --- |
| Prometheus | http://VM_IP:9090 |
| Node Exporter | http://VM_IP:9100/metrics |
| cAdvisor | http://VM_IP:8083 |
| Checkout Metrics | http://VM_IP:8082/health |
| Uptime Kuma | http://VM_IP:3001 |
| Mailpit | http://VM_IP:8025 (SMTP only on VM loopback port 1025) |
| Grafana | http://VM_IP:3000 |
| Elasticsearch | http://VM_IP:9200 |
| Kibana | http://VM_IP:5601 |
| Checkout Logging | http://VM_IP:8080/health |
| Filebeat | No public port; sends logs to Elasticsearch |
| APM Server | http://VM_IP:8200 |
| Order API | http://VM_IP:8081/health |
| Payment API | Docker internal network only |

## Prerequisites and VM checks

Run all commands in this section on your private VM. The examples assume the repository is cloned to `/opt/observability-bootcamp`. Adjust the paths if your clone is elsewhere.

```bash
cd /opt/observability-bootcamp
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

## Chapter-by-chapter startup order

Chapters 1–4 focus on concepts; you do not need to start any containers before Chapter 5. For manual Linux monitoring, explore `top`, `free -h`, `df -h`, `ss -lntp`, and `uptime`. These commands show snapshots of the current state and typically do not provide the historical data available in Prometheus.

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
cd /opt/observability-bootcamp/prometheus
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
cd /opt/observability-bootcamp/grafana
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
cd /opt/observability-bootcamp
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
cd /opt/observability-bootcamp/elasticsearch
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
cd /opt/observability-bootcamp/apm-server
sudo docker compose up -d
curl -i http://127.0.0.1:8200/
cd ../apm-demo
sudo docker compose up -d --build
curl -i http://127.0.0.1:8081/order/normal
```

With this order, trace and log data become available. This lab uses standalone APM Server version 9, not Fleet or Elastic Package Registry. [More details](apm-server/).

## Network access

Published services listen on `0.0.0.0` (all VM IPv4 interfaces). Connect directly to the VM address from your computer on a private, isolated network. On the VM:

```bash
ip -br -4 addr
```

In your laptop browser, open `http://VM_IP:9090` for Prometheus, `http://VM_IP:3000` for Grafana, `http://VM_IP:3001` for Kuma, and `http://VM_IP:5601` for Kibana. Replace VM_IP with the actual address. See the port table above.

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


## Docker installation (only if missing)

If Docker and Compose already work, skip installation. On a fresh Ubuntu VM, use the [official instructions](https://docs.docker.com/engine/install/ubuntu/). Do not remove or replace an existing Docker installation blindly. Review conflicting packages before any change.

```bash
sudo apt update
sudo apt install -y ca-certificates curl git python3 procps
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc
. /etc/os-release
```

If no existing Docker apt source is configured, create `/etc/apt/sources.list.d/docker.sources` with the following values (replace CODENAME and ARCH with the output of the checks). Do not overwrite an existing source.

```bash
echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}"
dpkg --print-architecture
```

```text
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: CODENAME
Components: stable
Architectures: ARCH
Signed-By: /etc/apt/keyrings/docker.asc
```

```bash
sudo apt update
sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
sudo systemctl start docker
sudo docker version
sudo docker compose version
```

If the signing key or repository is unavailable, stop and use an organization-approved source or existing trusted mirror; do not bypass certificate checks. For Docker registry access, see [NETWORK.md](NETWORK.md). Verify Docker uses the local default context and inspect DockerRootDir before mounting host paths.

## Verify the lab without a helper script

Run the command examples in the relevant tools' README. Confirm the full data flow rather than only container status.

| Chapter | Evidence |
| --- | --- |
| 5 | Four Prometheus targets UP; cAdvisor per-container metrics; Checkout 200/503; Kuma DOWN/UP and Mailpit messages |
| 6 | Prometheus Save & test; Explore query returns data; infrastructure, container and application panels |
| 7 | Contact point test **and** rule Firing/Resolved messages in Mailpit |
| 8 | Checkout NDJSON file; Filebeat test config/output; matching Request ID in Discover |
| 9 | Order → Payment waterfall, slow/fail modes and same trace.id in both services' logs |
| 10 | [Incident exercises and report](incident/) |

## Resource management and cleanup

Run `free -h`, `df -h`, `docker stats --no-stream` and `docker system df` before starting Elastic. When VM memory is limited, stop earlier chapter containers individually in their own directories using `docker compose stop`; preserve their named volumes. For Grafana SMTP or Kuma's socket overlay, use the same Compose files on subsequent up/recreate commands. Restart the required stack before each experiment. Never use `docker compose down -v` as a normal stop command. Do not commit logs, .env files, credentials or runtime data.
