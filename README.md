# Observability Bootcamp

A hands-on lab for the 20-hour Observability course, designed for interns and junior DevOps/SRE engineers.

In this project, you monitor a simple online store, explore metrics, create dashboards and alerts, collect logs, and trace a request across two services. All data is synthetic, and all tools run with Docker Compose.

## Two setup methods (choose one)

| Method | Best for | File location |
| --- | --- | --- |
| [Automated setup](setup-observability-lab.sh) | One-time VM preparation or instructors | Separate directories under `/opt` by default |
| [Manual setup](manual/README.md) | Step-by-step learning without running the setup script | Independent directories under `manual/` in this repository |

Both methods use the same images, ports, configurations, and sample applications. Manual setup does not require the main script. **Do not run both methods on the same VM at the same time**: container names and ports overlap. If you have already used the automated method, inspect its containers and volumes before switching. The previous installation is not removed automatically to avoid data loss.

## Prerequisites

- A private Ubuntu/Linux VM running native Linux Docker Engine and Docker Compose v2 (not Docker Desktop or rootless Docker).
- Recommended starting resources: 4 vCPUs, at least 8 GB of RAM, and 20 GB of free disk space. Running Elastic alongside the other tools is more comfortable with 12 GB of RAM and additional storage. Actual usage depends on data volume and runtime.
- SSH access, Git, curl, Python 3 (for the optional helper), and access to image registries and PyPI to build the APM application.
- An isolated, personal lab. **Not for production.** Elasticsearch security is disabled in this lab. Published ports listen on all VM IPv4 interfaces (`0.0.0.0`) for private network access. Run only on an isolated, trusted network; never expose these ports to the internet or an untrusted network. Node Exporter also has read access to the host filesystem and access to the host PID namespace.

Official Docker installation guide: [Docker Engine on Ubuntu](https://docs.docker.com/engine/install/ubuntu/). If Docker is already installed, do not remove or reinstall it.

## Learning path

| Chapter | Topic | Hands-on guide |
| --- | --- | --- |
| 1–4 | Monitoring and Observability, three pillars, Golden Signals, and tool architecture | Study the concepts and inspect Linux manually; no need to start the full stack yet |
| 5 | Prometheus, host/container/application metrics, Uptime Kuma and notifications | [Prometheus](manual/prometheus/), [Node Exporter](manual/node-exporter/), [cAdvisor](manual/cadvisor/), [Checkout Metrics](manual/checkout-metrics/), [Uptime Kuma](manual/uptime-kuma/), [Mailpit](manual/mailpit/) |
| 6 | Grafana, data sources, dashboards | [Grafana](manual/grafana/) |
| 7 | Infrastructure and application alerts, email | [Grafana: Alerting](manual/grafana/) |
| 8 | Centralized logging, analysis, and retention | [Elasticsearch](manual/elasticsearch/), [Kibana](manual/kibana/), [Checkout Logging](manual/checkout-logging/), [Filebeat](manual/filebeat/) |
| 9 | APM and distributed tracing | [APM Server](manual/apm-server/), [APM Demo](manual/apm-demo/) |
| 10 | Incident management and troubleshooting | [Final exercise](manual/incident/) |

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

## Automated setup

```bash
git clone https://github.com/mahdinzb/observability-bootcamp.git
cd observability-bootcamp
bash setup-observability-lab.sh --help
# Generate files under /opt and check Docker, networking, and prerequisites without starting containers
sudo bash setup-observability-lab.sh
# Optional: pull images and build sample applications
sudo /opt/observability-lab/labctl.sh pull
# Start tools chapter by chapter
sudo /opt/observability-lab/labctl.sh up 5
sudo /opt/observability-lab/labctl.sh test 5
sudo /opt/observability-lab/labctl.sh up 6
sudo /opt/observability-lab/labctl.sh up 8
sudo /opt/observability-lab/labctl.sh test 8
sudo /opt/observability-lab/labctl.sh up 9
sudo /opt/observability-lab/labctl.sh test 9
```

To preview the generated files only, run `bash setup-observability-lab.sh --files-only --base-dir /tmp/observability-preview`. Other options and limitations are documented in `--help`. The `--start` option starts the entire stack; this is not recommended when learning step by step.

## Manual setup (recommended for students)

```bash
sudo mkdir /opt/observability-bootcamp
sudo chown "$(id -u):$(id -g)" /opt/observability-bootcamp
git clone https://github.com/mahdinzb/observability-bootcamp.git /opt/observability-bootcamp
cd /opt/observability-bootcamp/manual
```

The commands above are for a new installation path only. If the directory already exists, skip mkdir/chown/clone and use your existing clone. You can also clone into your home directory and adjust the example paths. Follow the [complete manual setup guide](manual/README.md) for prerequisites, networking, and the startup order. Each tool has its own `sudo docker compose up -d` command, to be run inside its directory. Sample applications use `--build`. The main setup script is not required.

## Ports and access

Connect directly from your laptop to the VM's private IP address; an SSH tunnel is not required. Run `ip -br -4 addr` on the VM and replace `VM_IP` in the table with the actual address. Curl commands run inside the VM still use `127.0.0.1`. See the [manual setup guide](manual/README.md) for loopback-only access and security guidance.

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

## Updating an existing installation

`git pull` updates only the repository. With automated setup, generated files in `/opt/<tool>` are separate. The script intentionally does not overwrite modified files. Back up the installed files and update only the bind/listener addresses to match the new Compose files, then run `sudo docker compose up -d` for the relevant service. Do not change internal configurations or volumes. See the [migration details](manual/README.md).

## Add the new tools to an existing lab

For manual setup, pull the repo; start cAdvisor and Mailpit from their directories, and add the cAdvisor scrape job (recreate Prometheus without deleting its volume). For script-created installations, copy the new tool directories plus Kuma overlay and Grafana SMTP example into /opt after reviewing them; merge the cAdvisor job into the installed Prometheus config. See the [migration guide](manual/README.md). Never overwrite existing configuration files or volumes.

## Important notes

- Tool names and versions match the course script. The main Uptime Kuma tag is mutable; record the exact version before recording or testing.
- Never put SMTP passwords, tokens, user information, or real logs in Git or a public AI service. Use the Grafana example file.
- Stop a tool with `docker compose stop` in its directory. `docker compose down -v` deletes volume data and is not required during normal use.
- If your network is restricted, configure a trusted registry mirror according to your organization's or lab's policies. This repository does not modify Docker daemon or DNS settings.
- Dashboards, alert rules, and monitors are intentionally not preconfigured so students can build them during the relevant chapters.
