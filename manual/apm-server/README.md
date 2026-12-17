# APM Server — Chapter 9

APM agents inside applications send transactions, spans, errors, and APM metrics to APM Server. APM Server receives them and writes them to Elasticsearch; Kibana displays the data.

## Prerequisites

Elasticsearch and Kibana from Chapter 8 must be running on the shared observability network. Filebeat is needed for log/trace correlation, but it is not required for trace ingestion itself.

## Start APM Server

```bash
cd /opt/observability-bootcamp/manual/apm-server
sudo docker compose config --quiet
sudo docker compose pull
sudo docker compose up -d
sudo docker compose ps
sudo docker compose logs --tail=80 apm-server
curl -i http://127.0.0.1:8200/
```

The image is `docker.elastic.co/apm/apm-server:9.6.0`. It listens on 0.0.0.0:8200 inside the container so other containers on the same network can reach it. The host publishes `0.0.0.0:8200`, accessible at `http://VM_IP:8200` on the private network. Agents use `apm-server:8200` within the Docker network. Output goes to `http://elasticsearch:9200`. The `-E` flag overrides settings and `-e` sends logs to stderr.

## Is Elastic Package Registry required?

This setup runs **standalone APM Server version 9.x**, not Fleet-managed Elastic Agent or APM integration. Starting with version 9, Elasticsearch includes the built-in apm-data functionality for APM templates and pipelines. This standalone lab ingestion path therefore does not require a separate Fleet or Elastic Package Registry deployment. In version 8 and integration-based workflows, package installation and access to EPR may be prerequisites. Do not confuse those workflows with Chapter 9. See the [official APM 9 upgrade documentation](https://www.elastic.co/docs/solutions/observability/apm/upgrade-to-version-9).

This Compose configuration is for an isolated lab only and uses no secret token, authentication, or TLS. In production, enable secure transport and authentication for APM agents and TLS/authentication for Elasticsearch. Do not expose this endpoint publicly.

## Test ingestion

A 200 response at / confirms the listener is available, not that traces are stored. Start [APM Demo](../apm-demo/) and generate requests, then run:

```bash
curl -fsS 'http://127.0.0.1:9200/_data_stream/traces-apm-*?pretty'
curl -fsS 'http://127.0.0.1:9200/traces-apm-*/_count?pretty'
```

Allow time for agents to batch reports and for data to be indexed and refreshed. In Kibana → Observability → APM / Applications → Services, locate Order and Payment. Menu labels may vary across versions.

### Troubleshooting

- Listener is up but traces are missing: check agent enablement, server URL, service names, network, application and APM Server logs, Elasticsearch health, and data streams.
- DNS error: both APM applications and the server must join the observability network.
- Version compatibility: Elasticsearch, Kibana, and APM Server all use 9.6.0. Do not apply these settings to version 8 without checking compatibility.
- Stop with `sudo docker compose stop`; APM data is stored in Elasticsearch.

Documentation: [Standalone APM Server](https://www.elastic.co/docs/solutions/observability/apm/apm-server/binary) · [APM v9 changes](https://www.elastic.co/docs/solutions/observability/apm/upgrade-to-version-9)

> Replace `VM_IP` with the VM's private IPv4 address. Run only on an isolated lab network. See the [access and loopback guide](../README.md).
