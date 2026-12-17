# Incident Management — Chapter 10

Final exercise: a test store is healthy in normal mode, but some orders fail or become slow. The goal is to identify symptoms, narrow the scope, take controlled action, and produce a documented report, not memorize tools.

## Scenario 1: Health checks pass, but checkout fails

From the lab VM, with Checkout Metrics running:

```bash
curl -i http://127.0.0.1:8082/health
curl -i http://127.0.0.1:8082/checkout
curl -i http://127.0.0.1:8082/checkout/fail
```

- Distinguish an availability endpoint from the behavior of an actual user request.
- Inspect request rate and error rate in Grafana; record the observation time and actual time range.
- Healthy CPU/RAM does not prove that the service is healthy. Errors may come from application logic or a dependency.
- Reproduce the same scenario in Checkout Logging on port 8080 and search for the request ID in Kibana. These are separate application instances; do not expect the first instance's request ID in Filebeat.

## Scenario 2: Slow dependency

```bash
curl -i http://127.0.0.1:8081/order/slow
curl -i http://127.0.0.1:8081/order/fail
```

In APM, find the Order → Payment flow by trace ID. Compare HTTP status, transaction/span duration, correlated logs, and dependency errors. Distinguish the symptom (slow Order) from the cause (the synthetic Payment delay in this example).

## Scenario 3: Recoverable dependency outage

Only in this lab, with Checkout Metrics running, execute the following from the checkout-metrics directory:

```bash
sudo docker compose stop checkout-demo
# Observe Kuma DOWN and Prometheus up=0 after the check/scrape interval.
sudo docker compose start checkout-demo
curl -i http://127.0.0.1:8082/health
```

After recovery, check target/monitor status, a real test request, and charts again. If the alert has not resolved, inspect the evaluation interval, query window, pending period, and keep-firing period.

## Simple runbook

| Section | Question |
| --- | --- |
| Alert / impact | What symptom did we observe, and who or what is affected? |
| First checks | Can we reproduce the problem? What do metrics, logs, and traces tell us? |
| Limited action | What simple, reversible action can we take? What permissions and risks apply? |
| Verification | What evidence confirms that the service recovered after the action? |
| Escalation | If unresolved, what evidence will we share with a senior engineer or service owner? |

Junior engineers do not need to resolve every issue alone. Clearly document access limitations, completed tests, observed errors, and current hypotheses.

## Blameless postmortem template

```markdown
# Incident: [Title]
- Date/time range and environment:
- Observable impact (request counts/duration if available):
- Summary:
- Timeline (UTC or specified timezone):
- Evidence from metrics / logs / traces:
- Root cause or hypothesis and remaining uncertainties:
- Immediate action and recovery verification:
- What went well / what could improve:
- Action items: task, owner, follow-up date:
```

For a real incident, avoid unsupported assumptions and blaming individuals. Share only synthetic or sanitized data with AI services; validate suggested outputs against official documentation and test them in the lab first.
