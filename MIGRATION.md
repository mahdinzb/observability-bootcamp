# Upgrade from the previous directory layout

New students should use README.md directly. This guide is only for an existing clone that still contains the old manual directory. The old installer/helper is retired. The new tool directory names are unchanged, so default Compose project names and named volumes remain the same; bind mounts must point to the new paths. Do not use down -v.

1. Before pulling, stop and remove the old lab containers (not volumes) using `docker compose down` inside each old tool directory that you actually used. For Grafana or Kuma with overlays, include both Compose files. External observability network should remain. Check `docker ps -a` and `docker volume ls`. Do not remove containers belonging to other projects.
2. Back up the entire existing directory outside the clone, including ignored logs, credentials and modified config. Use a protected directory; this may contain SMTP secrets.

```bash
cd /opt/observability-bootcamp
backup="/opt/observability-bootcamp-backup-$(date +%Y%m%d-%H%M%S)"
sudo mkdir -m 700 "$backup"
sudo cp -a manual "$backup/"
git status --short
```

3. Review changes. If you have local tracked edits, commit them on a separate local branch or stash them with `git stash push -m "before lab layout migration"`. Do not blindly pop a stash onto the new layout. Then:

```bash
git pull --ff-only
```

4. Restore only runtime files and intended customization, not old Compose files. Use the actual backup path. If preserving Filebeat state, the files may be re-read depending on saved file identity; check for duplicates. Compare old/new Prometheus config and the four target jobs before merging changes.

```bash
sudo cp -an "$backup/manual/observability-logs/." observability-logs/
# Only if these existed and you want to keep them:
# sudo cp -an "$backup/manual/checkout-metrics/logs" checkout-metrics/
# sudo cp -an "$backup/manual/grafana/.env.smtp" grafana/.env.smtp
```

5. Confirm the existing Docker network and volume names. Start only the needed chapter using the new paths. Existing named volumes are reused when the original default project names were used; if COMPOSE_PROJECT_NAME or -p was used, explicitly preserve that project name. If a collision appears, inspect container ownership and configuration rather than removing unrelated containers. Never delete the backup or old runtime files until you have verified data and settings.

For prior installer-generated directories directly under /opt, stop their containers without deleting volumes, back up individual configs/logs, and apply the same careful migration. Do not run both installations at once.
