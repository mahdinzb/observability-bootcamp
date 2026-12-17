# Mailpit — Chapters 5 and 7

Mailpit captures test email locally and displays it in a web inbox. It is not a production mail relay and does not send messages to real recipients in this lab.

## Start

```bash
cd /opt/observability-bootcamp/manual/mailpit
sudo docker compose up -d
sudo docker compose ps
curl -fsS http://127.0.0.1:8025/ >/dev/null
```

Open http://VM_IP:8025 from the laptop. Both Kuma and Grafana run in host-network mode, so their SMTP host is 127.0.0.1:1025. SMTP is deliberately bound to loopback; the web UI is for the isolated private lab network only. No auth or TLS; never expose or use real addresses, secrets or production data.

## Send a test from Uptime Kuma

In Settings / Notifications (or the monitor's notification configuration), create an Email (SMTP) notification:

- Host: 127.0.0.1
- Port: 1025
- Security: no TLS or STARTTLS (lab only); username and password empty.
- From: kuma@lab.example
- To: student@lab.example

Send a test, inspect the received message in Mailpit, and attach the notification to the Checkout monitor. Stop checkout-demo in the Checkout Metrics Compose directory, wait for DOWN and the email, start it again, and observe recovery and its notification. The inbox accepts example addresses without external delivery.

## Grafana (Chapter 7)

See [Grafana SMTP setup](../grafana/README.md). Use the same Mailpit inbox; sender grafana@lab.example, receiver student@lab.example. A test email checks delivery, not alert rule evaluation.

Documentation: [Mailpit Docker](https://mailpit.axllent.org/docs/install/docker/), [Mailpit configuration](https://mailpit.axllent.org/docs/configuration/).
