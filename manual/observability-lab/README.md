# Optional helper: labctl.sh

This utility is extracted from the main course script and resolves paths relative to itself. Step-by-step Compose startup does not depend on it. First complete the [manual setup guide](../README.md) for Docker, sysctl, networking, and permissions. From the manual directory:

```bash
bash observability-lab/labctl.sh --help
sudo bash observability-lab/labctl.sh validate
sudo bash observability-lab/labctl.sh status
```

| Command after labctl.sh | Purpose |
| --- | --- |
| pull | Pull tool and base images and build the three application components |
| up 5 / up kuma | Start metrics, cAdvisor, Mailpit and Kuma / start Kuma only |
| up 6 / up 7 | Metrics + Grafana |
| up 8 | Logging stack |
| up 9 | Logging + APM |
| up all | Start the entire stack |
| test 5 / test 6 / test kuma | Test connectivity and metrics (test 5 expects four UP targets, running Kuma and Mailpit) |
| test 8 | Test log ingestion and request ID |
| test 9 | Test two-service APM and log/trace correlation |
| traffic | Generate successful and failed Checkout Metrics requests |
| load | Generate 80 slow requests using 8 concurrent clients, lab only |
| stop all | Stop projects without deleting volumes |

Test example:

```bash
sudo bash observability-lab/labctl.sh test 5
sudo bash observability-lab/labctl.sh test 8
sudo bash observability-lab/labctl.sh test 9
```

Tests assume the relevant stacks are running and do not automatically verify manually configured dashboards, contact points, or Kuma monitors. `up all` starts every project; if RAM is limited, use separate Compose commands. Investigate exact test messages and relevant service logs rather than blindly resetting or deleting volumes.

If an error refers to setup, it means the prerequisites must be ready; manual installation does not require the setup script. If a container belongs to another installation path, stop and inspect ownership and data before proceeding.

Use `up cadvisor` or `up mailpit` and corresponding `test` commands to operate these tools individually. The Docker socket overlay for Kuma is intentionally opt-in and must be applied manually.
