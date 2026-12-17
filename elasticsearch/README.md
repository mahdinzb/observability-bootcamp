# Elasticsearch — Chapter 8

Elasticsearch indexes structured log and trace data so you can search, filter, and aggregate it. The course uses a single node.

## Prerequisites and startup

Complete the network and `vm.max_map_count` steps in the [setup guide](../README.md). This tool's configuration contains:

- Image: `docker.elastic.co/elasticsearch/elasticsearch:9.6.0`.
- `discovery.type: single-node`: run without a multi-node cluster.
- `xpack.security.enabled: "false"`: for a private lab only. Production requires security, TLS, users, and access controls.
- `mem_limit: 2g`: educational container memory limit, not production sizing.
- `0.0.0.0:9200:9200`: API available from the VM and private network; use `http://VM_IP:9200` from your laptop, or `http://elasticsearch:9200` from containers on the shared network.
- Named volume `elasticsearch_data`: preserves data across restarts.

```bash
cd /opt/observability-bootcamp/elasticsearch
sudo docker compose config --quiet
sudo docker compose pull
sudo docker compose up -d
sudo docker compose ps
sudo docker compose logs --tail=80
```

Once Elasticsearch is ready:

```bash
curl -fsS http://127.0.0.1:9200/?pretty
curl -fsS 'http://127.0.0.1:9200/_cluster/health?wait_for_status=yellow&timeout=5s&pretty'
curl -fsS 'http://127.0.0.1:9200/_cat/indices?v'
curl -fsS 'http://127.0.0.1:9200/_data_stream?pretty'
```

Yellow status on a single node may indicate unassigned replicas, not necessarily an ingestion problem. Red status or timed_out requires investigation. An index or data stream is created after the first data arrives from Filebeat/APM; its absence before ingestion is normal.

### Single-node cluster status

`GET _cat/shards?v` and `GET _cluster/allocation/explain` in Kibana Console show unassigned shards. Yellow means all primary shards are assigned but one or more replicas are missing. A replica of a primary cannot be assigned to the same node. Internal Kibana indices may request replicas, so yellow is expected in this lab; do not alter system indices merely to turn health green. Green means all primary and replica shards assigned, red means at least one primary missing. A replica on a separate node provides redundancy, not a backup.

## Retention and disk space

Retention is introduced at a conceptual level in this course. Log growth depends on event volume and retention duration. The lab does not create a course-specific deletion policy by default; a tool or data stream may have its own default policy. Inspect usage with:

```bash
curl -fsS 'http://127.0.0.1:9200/_cat/indices?v&h=health,index,docs.count,store.size'
curl -fsS 'http://127.0.0.1:9200/_ilm/status?pretty'
curl -fsS 'http://127.0.0.1:9200/_ilm/policy?pretty'
curl -fsS 'http://127.0.0.1:9200/_data_stream/filebeat-*?pretty'
sudo docker system df
```

For log retention, open Kibana → Stack Management → Index Lifecycle Policies / Data Streams and inspect the relevant policy. Creating policies or changing retention for real data outside this lab requires a decision and approval. Rollover switches the write index based on age or size; Delete determines when data is removed. Before deleting, check data age, backups, and impact on the team. A deletion command is intentionally not provided.

## Troubleshooting

- Low `vm.max_map_count`: adjust sysctl on the host as described in the main guide.
- Exit 137 or OOM: check logs, `docker stats --no-stream`, and host RAM; stop earlier chapter tools if required.
- `elasticsearch:9200` does not resolve: inspect shared network membership with `sudo docker network inspect observability`.
- Full disk or high watermark: check `df -h` and Docker disk usage. If data becomes read-only, resolve the storage shortage without blindly deleting data.
- `sudo docker compose stop` preserves data. Do not expose the service publicly.

Documentation: [Docker](https://www.elastic.co/docs/deploy-manage/deploy/self-managed/install-elasticsearch-docker-prod) · [Data streams](https://www.elastic.co/docs/manage-data/data-store/data-streams) · [ILM](https://www.elastic.co/docs/manage-data/lifecycle/index-lifecycle-management)

> Replace `VM_IP` with the VM's private IPv4 address. Run only on an isolated lab network. See the [access and loopback guide](../README.md).
