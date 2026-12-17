# Uptime Kuma — End of Chapter 5

Kuma sends periodic HTTP requests from outside a service to check endpoint availability. Prometheus mainly scrapes metrics; alongside it, Kuma provides simple availability monitoring and downtime history.

## Startup

Start [Checkout Metrics](../checkout-metrics/) first.

```bash
cd /opt/observability-bootcamp/manual/uptime-kuma
sudo docker compose config --quiet
sudo docker compose pull
sudo docker compose up -d
sudo docker compose ps
curl -fsS http://127.0.0.1:3001/ >/dev/null
```

- Image: `louislam/uptime-kuma:2` (the major-version tag is mutable; record the exact tested version to reproduce your recording).
- `network_mode: host`: accesses Checkout through the host's loopback interface without changing the app's published port.
- `UPTIME_KUMA_HOST=0.0.0.0`: the web UI listens on all VM IPv4 interfaces at the standard port 3001.
- The `kuma_data` volume stores settings, accounts, monitors, and history.

Open `http://VM_IP:3001` from your laptop on the private network. Select SQLite for this simple lab; production database selection depends on monitor count, workload, backup and availability requirements. Create the initial admin account with a unique password.

## Create two monitors

1. Add New Monitor.
2. Select the `HTTP(s)` monitor type.
3. Name it Checkout Health, use the URL below, and set an interval such as 30 seconds.
4. Save and observe the successful status.
5. Create a second monitor named Checkout Request.

| Name | URL from Kuma's perspective |
| --- | --- |
| Checkout Health | http://127.0.0.1:8082/health |
| Checkout Request | http://127.0.0.1:8082/checkout |

Inside a regular bridge-network container, 127.0.0.1 would refer to the container itself. Host networking allows Kuma to access the VM loopback interface. Both endpoints belong to the same application but check different paths.

## Outage and recovery exercise

```bash
cd ../checkout-metrics
sudo docker compose stop checkout-demo
# Wait for at least one or more check intervals according to the retry settings.
sudo docker compose start checkout-demo
```

Observe DOWN, then UP, and the incident history in the UI. To demonstrate API errors, create a temporary monitor for `/checkout/fail`, which is expected to return 503. Disable the sample monitor after the exercise. Use synthetic routes for practice.

## Troubleshooting

- Kuma UI unavailable: inspect logs, port 3001, network access, and the listener.
- UI works but a monitor is DOWN: curl the same URL from the VM; check the URL, HTTP status, timeout, and retry interval.
- A healthy UI alone does not prove that monitoring or notification delivery works.
- For real notifications, manually configure and test a notification provider. Do not store secrets in Git.

Documentation: [Uptime Kuma](https://github.com/louislam/uptime-kuma) · [Environment variables](https://github.com/louislam/uptime-kuma/wiki/Environment-Variables)

> Replace `VM_IP` with the VM's private IPv4 address. Run only on an isolated lab network. See the [access and loopback guide](../README.md).

## Docker monitoring and email (second Kuma lesson)

Enable the Docker socket only for this dedicated lab demonstration:

```bash
cd /opt/observability-bootcamp/manual/uptime-kuma
sudo docker compose -f compose.yaml -f compose.docker.yaml up -d
```

In Settings → Docker Hosts (or the Docker Container monitor setup), add a Docker host using **Socket** and `/var/run/docker.sock`. Test the connection. Create a Docker Container monitor for the container name `checkout-metrics` (not the Compose service name). Compare it with the existing HTTP monitors.

**Security:** The optional socket mount exposes powerful Docker API access. The `:ro` flag does not make the API read-only. Do not expose Docker TCP port 2375 or use this configuration on a production host. Remove the overlay after the demonstration with `sudo docker compose -f compose.yaml up -d`; the existing Kuma data volume remains intact.

Start [Mailpit](../mailpit/) and configure an Email (SMTP) notification, then attach it to the Checkout monitor. Test delivery, stop Checkout, wait for the DOWN message, start Checkout, then inspect recovery in Mailpit. A running container does not guarantee a successful HTTP request; cAdvisor separately reports resource metrics.

Documentation: [Docker container monitoring](https://github.com/louislam/uptime-kuma/wiki/How-to-Monitor-Docker-Containers).
