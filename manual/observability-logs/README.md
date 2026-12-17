# Shared log directory (runtime)

Only this README is tracked in Git. Running the applications creates the following files:

- `demo.ndjson`: Checkout Logging (Chapter 8)
- `order-api.ndjson` and `payment-api.ndjson`: APM Demo (Chapter 9)

The directory is mounted read-write for applications and read-only for Filebeat. With manual setup, the path is `/opt/observability-bootcamp/manual/observability-logs` (or your clone location). Automated setup uses `/opt/observability-logs` by default.

Do not commit runtime files, credentials, PII, or real data. Even sample data requires storage and retention management. Runtime files are intentionally gitignored.
