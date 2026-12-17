# Filebeat — Chapter 8

Filebeat acts as an agent that reads log files and sends parsed events to Elasticsearch. Kibana does not read the file directly.

## Prerequisites

- [Running Elasticsearch](../elasticsearch/).
- [Checkout Logging](../checkout-logging/) generating a log file.
- The shared `observability` bridge network.
- `../observability-logs` is the shared directory.

```bash
cd /opt/observability-bootcamp/filebeat
mkdir -p ../observability-logs
sudo chown root:root filebeat.yml
sudo chmod 644 filebeat.yml
sudo docker compose config --quiet
sudo docker compose pull
sudo docker compose up -d
sudo docker compose exec -T filebeat filebeat test config -e
sudo docker compose exec -T filebeat filebeat test output -e
sudo docker compose logs --tail=100 filebeat
```

The image is `docker.elastic.co/beats/filebeat:9.6.0`. Filebeat runs as root inside the container so it can read the sample files. Both the configuration and log directory are mounted read-only. Configuration permission checks remain enabled; we deliberately do not use `--strict.perms=false`.

## filebeat.yml

| Setting | Purpose |
| --- | --- |
| filestream | Tracks log files; use a stable, unique input ID |
| paths: /logs/*.ndjson | Reads Checkout and Order/Payment sample files |
| parsers.ndjson | Parses each JSON line; an empty target puts fields at the root |
| add_error_key | Identifies JSON parsing errors |
| timestamp processor | Converts event_time to @timestamp using the time layout |
| output.elasticsearch | Sends events to `http://elasticsearch:9200` on the shared network |
| filebeat_data | Volume that stores state and registry file positions |

In newer Filebeat versions, a growing fingerprint can identify small files progressively. Waiting for a fixed minimum of 1024 bytes applies to older behavior or when growing is disabled. Generate several requests for the demo so Discover has enough data. See the [file identity documentation](https://www.elastic.co/docs/reference/beats/filebeat/file-identity).

## End-to-end test

```bash
curl -i http://127.0.0.1:8080/checkout/fail
for i in {1..8}; do curl -fsS http://127.0.0.1:8080/checkout >/dev/null; done
sudo wc -c ../observability-logs/demo.ndjson
sudo docker compose logs --tail=80
curl -fsS 'http://127.0.0.1:9200/_data_stream/filebeat-*?pretty'
curl -fsS 'http://127.0.0.1:9200/filebeat-*/_count?pretty'
```

A data stream may appear only after the first successful send and refresh. A running container alone is not enough. In [Kibana Discover](../kibana/), create a data view using `filebeat-*` and @timestamp, then search for the failed request ID. This is stronger evidence than checking the total document count.

### Discover modes

For this beginner course use Switch to Classic if the UI opens ES|QL. Select the filebeat-* data view and @timestamp. A KQL filter such as `http.request.id: "REQUEST_ID"` or `trace.id: "TRACE_ID"` must use a real ID from a request. In ES|QL, use `FROM filebeat-* | WHERE trace.id == "TRACE_ID"` instead; a bare FROM is not a trace filter.

## Troubleshooting workflow

1. Source: curl the application, run `sudo ls -l ../observability-logs` and `tail`. Is a new log entry written?
2. Agent: inspect `docker compose ps`, `logs`, `test config`, and `test output`.
3. Network: are Elasticsearch and Filebeat connected to the observability network?
4. Storage: check Elasticsearch health, data streams, and document count.
5. UI: check the data view, time range, timestamp, and KQL.
6. Permission errors: filebeat.yml must be root-owned and not group- or world-writable. Recreate the container after config changes so the bind mount reads the updated file inode.

Deleting the registry is not the first troubleshooting step; it can cause files to be reread and duplicate logs. Stopping with `sudo docker compose stop` does not delete the registry.

Documentation: [Filebeat Docker](https://www.elastic.co/docs/reference/beats/filebeat/running-on-docker) · [Filestream](https://www.elastic.co/docs/reference/beats/filebeat/filebeat-input-filestream)
