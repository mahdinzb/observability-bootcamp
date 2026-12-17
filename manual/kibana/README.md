# Kibana — Chapters 8 and 9

Kibana is the interface for working with Elasticsearch data. This course uses Discover, KQL, a simple visualization, and APM.

## Startup

[Elasticsearch](../elasticsearch/) must be ready first.

```bash
cd /opt/observability-bootcamp/manual/kibana
sudo docker compose config --quiet
sudo docker compose pull
sudo docker compose up -d
sudo docker compose ps
sudo docker compose logs --tail=80
curl -fsS http://127.0.0.1:5601/api/status
```

`docker.elastic.co/kibana/kibana:9.6.0` matches the Elasticsearch version. `ELASTICSEARCH_HOSTS` uses the service name on the shared observability bridge network. The container uses `mem_limit: 2g`, and port 5601 is published on all VM IPv4 interfaces. After a few minutes, the API status should be available. Open `http://VM_IP:5601` from your laptop on the private network.

## Discover after starting Filebeat

1. Start [Checkout Logging](../checkout-logging/) and [Filebeat](../filebeat/), and generate several successful and failed requests.
2. In Discover, create a data view using the pattern `filebeat-*` and select `@timestamp` as the time field.
3. Check the Last 15 minutes time range and refresh.
4. Add the columns `service.name`, `log.level`, `message`, `http.request.id`, and `http.response.status_code`.
5. Try KQL in the search bar:

```text
service.name: "checkout-demo"
log.level: "error"
http.response.status_code: 503
http.request.id: "REPLACE_WITH_REQUEST_ID"
service.name: "checkout-demo" and log.level: "error"
```

For one request ID, read the received, synthetic failure, and completed events in timestamp order. KQL is used for filtering and differs from Elasticsearch Query DSL.

## Simple visualization

In Visualize Library → Lens (or Discover → Visualize), select the filebeat-* data view. Create a count chart over time, and compare using a breakdown by `log.level` or a filter for status 503. The goal is to see the error trend, not design a complex dashboard. In the next APM chapter, use Applications/Services.

## Troubleshooting

- Server not ready yet: check Kibana logs, Elasticsearch health, network, and allow sufficient startup time.
- Empty Discover: run `curl .../filebeat-*/_count` from the VM (quote the URL), and check data view, KQL, timestamp, and time range.
- Data stream count differs from Discover: check filters and time range; index refresh may introduce a short delay.
- `sudo docker compose stop` safely stops the service; saved objects are stored in Elasticsearch.

Documentation: [Discover](https://www.elastic.co/docs/explore-analyze/discover) · [KQL](https://www.elastic.co/docs/reference/query-languages/kql) · [Lens](https://www.elastic.co/docs/explore-analyze/visualize/lens)

> Replace `VM_IP` with the VM's private IPv4 address. Run only on an isolated lab network. See the [access and loopback guide](../README.md).
