#!/usr/bin/env bash
# Control the independent Linux VM lab projects. Stops never remove volumes.
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
PROJECTS=(prometheus node-exporter cadvisor checkout-metrics mailpit uptime-kuma grafana elasticsearch kibana checkout-logging filebeat apm-server apm-demo)

say() { printf '\n[lab] %s\n' "$*"; }
die() { printf '\n[lab] ERROR: %s\n' "$*" >&2; exit 1; }
usage() {
  cat <<'HELP'
Usage: labctl.sh COMMAND [5|6|8|9|kuma|cadvisor|mailpit|all]
  pull          Pull all tool/base images and build both demo applications
  validate      Validate all Compose files without printing secrets
  up 5          Prometheus, Node Exporter, cAdvisor, Checkout metrics, Mailpit, Uptime Kuma
  up kuma       Start only Uptime Kuma (no Docker socket overlay)
  up cadvisor   Start only cAdvisor
  up mailpit    Start only Mailpit
  up 6          Metrics stack + Grafana (chapter 7 also uses Grafana)
  up 8          Elasticsearch, Kibana, Checkout logs, Filebeat
  up 9          Logging stack + APM Server, Order and Payment APIs
  up all        Start all services in dependency order
  test 5|6|8|9  Run chapter smoke tests (services must be running)
  test kuma     Check Kuma web UI and Checkout health endpoint
  test cadvisor Check cAdvisor metrics endpoint
  test mailpit  Check Mailpit web UI
  test all      Run every smoke test, including ingestion and trace correlation
  status        List containers for all the lab projects
  stop all      Stop lab containers without deleting data or volumes
  traffic       Send normal and failed Checkout metric requests
  load          Concurrent slow Checkout requests (four workers + queue)
HELP
}
if [[ ${1:-} == "-h" || ${1:-} == "--help" || $# == 0 ]]; then usage; exit 0; fi
command -v docker >/dev/null || die "Docker is missing. Run the setup script first."
docker info >/dev/null 2>&1 || die "Cannot connect to Docker. Use sudo or check the Docker service."
docker compose version >/dev/null 2>&1 || die "Docker Compose v2 plugin is missing."

compose() {
  local project=$1; shift
  local opts=(-f "$ROOT/$project/compose.yaml")
  if [[ $project == grafana && -f "$ROOT/grafana/.env.smtp" ]]; then
    opts+=(-f "$ROOT/grafana/compose.smtp.yaml")
  fi
  docker compose --project-directory "$ROOT/$project" "${opts[@]}" "$@"
}
ensure_network() {
  if docker network inspect observability >/dev/null 2>&1; then
    [[ "$(docker network inspect -f '{{.Driver}}' observability)" == bridge ]] ||
      die "A network named observability exists but is not a bridge network."
  else
    docker network create --label com.observability.bootcamp=true observability >/dev/null
  fi
}
check_container() {
  local container=$1 project=$2 working_dir
  if docker inspect --type container "$container" >/dev/null 2>&1; then
    working_dir=$(docker inspect --type container -f '{{index .Config.Labels "com.docker.compose.project.working_dir"}}' "$container")
    [[ "$working_dir" == "$ROOT/$project" ]] ||
      die "Container '$container' belongs to another project ($working_dir); do not remove it automatically."
  fi
}
guard_project() {
  local project=$1
  case "$project" in
    apm-demo)
      check_container order-api apm-demo
      check_container payment-api apm-demo ;;
    *) check_container "$project" "$project" ;;
  esac
}
up_project() {
  local project=$1; shift
  guard_project "$project"
  say "Starting $project"
  compose "$project" config --quiet
  compose "$project" up -d "$@"
}
wait_for() {
  local label=$1 seconds=$2; shift 2
  local deadline=$((SECONDS + seconds))
  while ! "$@" >/dev/null 2>&1; do
    (( SECONDS < deadline )) || die "Timed out waiting for $label. Inspect the relevant 'docker compose logs --tail=80'."
    sleep 2
  done
  printf '[OK] %s\n' "$label"
}
http_ok() { curl -fsS --max-time 5 "$1" >/dev/null; }
es_ready() {
  curl -fsS --max-time 5 'http://127.0.0.1:9200/_cluster/health?wait_for_status=yellow&timeout=3s' |
    python3 -c 'import json,sys; d=json.load(sys.stdin); assert not d.get("timed_out") and d.get("status") in ("yellow","green")'
}
kibana_ok() {
  curl -fsS --max-time 5 http://127.0.0.1:5601/api/status |
    python3 -c 'import json,sys; assert json.load(sys.stdin)["status"]["overall"]["level"] == "available"'
}
prom_has_all_targets() {
  curl -fsS --max-time 5 --get http://127.0.0.1:9090/api/v1/query --data-urlencode 'query=up' |
    python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["status"]=="success"; up={r["metric"].get("job") for r in d["data"]["result"] if r["value"][1]=="1"}; assert {"prometheus","node","checkout","cadvisor"} <= up'
}
es_count() {
  local pattern=$1 field=$2 value=$3
  local query
  query=$(python3 -c 'import json,sys; print(json.dumps({"query":{"term":{sys.argv[1]:sys.argv[2]}}}))' "$field" "$value")
  curl -fsS --max-time 5 -X POST "http://127.0.0.1:9200/${pattern}/_count" \
    -H 'Content-Type: application/json' --data-binary "$query" |
    python3 -c 'import json,sys; assert json.load(sys.stdin)["count"] > 0'
}
trace_has_services() {
  local id=$1
  local query
  query=$(python3 -c 'import json,sys; print(json.dumps({"size":0,"query":{"term":{"trace.id":sys.argv[1]}},"aggs":{"services":{"terms":{"field":"service.name","size":10}}}}))' "$id")
  curl -fsS --max-time 5 -X POST "http://127.0.0.1:9200/traces-apm-*/_search" \
    -H 'Content-Type: application/json' --data-binary "$query" |
    python3 -c 'import json,sys; d=json.load(sys.stdin); assert {"order-api","payment-api"} <= {x["key"] for x in d["aggregations"]["services"]["buckets"]}'
}

up5() {
  up_project prometheus
  wait_for 'Prometheus' 90 http_ok http://127.0.0.1:9090/-/ready
  compose prometheus exec -T prometheus promtool check config /etc/prometheus/prometheus.yml
  up_project node-exporter
  wait_for 'Node Exporter' 90 http_ok http://127.0.0.1:9100/metrics
  up_cadvisor
  up_project checkout-metrics --build
  wait_for 'Checkout metrics' 90 http_ok http://127.0.0.1:8082/health
  up_mailpit
  up_kuma
}
up_cadvisor() {
  up_project cadvisor
  wait_for "cAdvisor metrics" 90 http_ok http://127.0.0.1:8083/metrics
}
up_mailpit() {
  up_project mailpit
  wait_for "Mailpit web UI" 90 http_ok http://127.0.0.1:8025/
}
up_kuma() {
  up_project uptime-kuma
  wait_for 'Uptime Kuma web UI' 120 http_ok http://127.0.0.1:3001/
  say 'Create the initial account and HTTP monitors manually in the lesson.'
}
up6() {
  up5
  up_project grafana
  wait_for 'Grafana' 120 http_ok http://127.0.0.1:3000/api/health
}
up8() {
  ensure_network
  local count
  count=$(sysctl -n vm.max_map_count 2>/dev/null || echo 0)
  (( count >= 1048576 )) || die "Apply the setup script first: vm.max_map_count must be >=1048576."
  up_project elasticsearch
  wait_for 'Elasticsearch' 240 es_ready
  up_project kibana
  wait_for 'Kibana available' 360 kibana_ok
  up_project checkout-logging --build
  wait_for 'Checkout logging' 90 http_ok http://127.0.0.1:8080/health
  up_project filebeat
  compose filebeat exec -T filebeat filebeat test config -e
  compose filebeat exec -T filebeat filebeat test output -e
}
up9extra() {
  ensure_network
  up_project apm-server
  wait_for 'APM Server listener' 120 http_ok http://127.0.0.1:8200/
  up_project apm-demo --build
  wait_for 'Order API' 90 http_ok http://127.0.0.1:8081/health
}
up9() { up8; up9extra; }

expected() {
  local status=$1 url=$2 actual; shift 2
  actual=$(curl -sS --max-time 15 -o /dev/null -w '%{http_code}' "$@" "$url")
  [[ "$actual" == "$status" ]] || die "$url returned $actual, expected $status."
  printf '[OK] HTTP %s %s\n' "$status" "$url"
}
test5() {
  say 'Testing the metrics pipeline'
  wait_for 'Prometheus readiness' 30 http_ok http://127.0.0.1:9090/-/ready
  wait_for 'All four Prometheus targets UP' 90 prom_has_all_targets
  expected 200 http://127.0.0.1:8082/checkout
  expected 503 http://127.0.0.1:8082/checkout/fail
  expected 200 http://127.0.0.1:8082/checkout/slow
  local metrics
  metrics=$(curl -fsS --max-time 5 http://127.0.0.1:8082/metrics)
  grep -q '^checkout_requests_total{status="503"}' <<<"$metrics"
  grep -q '^checkout_request_duration_seconds_bucket{' <<<"$metrics"
  grep -q '^checkout_workers_busy ' <<<"$metrics"
  grep -q '^checkout_queue_waiting ' <<<"$metrics"
  printf '[OK] Counter, Histogram and Gauge exposed\n'
  test_cadvisor
  test_mailpit
  test_kuma
}
test_cadvisor() { wait_for "cAdvisor metrics" 30 http_ok http://127.0.0.1:8083/metrics; }
test_mailpit() { wait_for "Mailpit UI" 30 http_ok http://127.0.0.1:8025/; }
test_kuma() {
  wait_for 'Uptime Kuma web UI' 30 http_ok http://127.0.0.1:3001/
  expected 200 http://127.0.0.1:8082/health
  expected 200 http://127.0.0.1:8082/checkout
  say 'UI and target endpoints reachable; configure and verify the monitors manually.'
}
test6() {
  test5
  wait_for 'Grafana health API' 30 http_ok http://127.0.0.1:3000/api/health
  say 'Grafana data source/dashboard and SMTP are intentionally configured in the lessons.'
}
test8() {
  say 'Testing the file log pipeline'
  wait_for 'Elasticsearch' 60 http_ok http://127.0.0.1:9200/
  wait_for 'Kibana available' 120 kibana_ok
  compose filebeat exec -T filebeat filebeat test config -e
  compose filebeat exec -T filebeat filebeat test output -e
  local header id
  header=$(mktemp)
  expected 503 http://127.0.0.1:8080/checkout/fail -D "$header"
  id=$(awk -F ': *' 'tolower($1)=="x-request-id"{gsub(/\r/,"",$2);print $2}' "$header")
  rm -f -- "$header"
  [[ "$id" =~ ^[0-9a-f]{12}$ ]] || die 'No valid X-Request-ID from the Checkout app.'
  for _ in {1..8}; do curl -fsS --max-time 10 http://127.0.0.1:8080/checkout >/dev/null; done
  wait_for "Filebeat indexed Request ID $id" 180 es_count 'filebeat-*' 'http.request.id' "$id"
}
test9extra() {
  say 'Testing APM tracing and log correlation'
  wait_for 'APM Server listener' 30 http_ok http://127.0.0.1:8200/
  wait_for 'Order API' 30 http_ok http://127.0.0.1:8081/health
  local normal id
  normal=$(curl -fsS --max-time 10 http://127.0.0.1:8081/order/normal)
  id=$(python3 -c 'import json,sys; print(json.load(sys.stdin)["trace_id"] or "")' <<<"$normal")
  [[ "$id" =~ ^[0-9a-f]{32}$ ]] || die "Order returned no valid trace_id; inspect APM agent configuration."
  expected 200 http://127.0.0.1:8081/order/slow
  expected 502 http://127.0.0.1:8081/order/fail
  for _ in {1..6}; do curl -fsS --max-time 10 http://127.0.0.1:8081/order/normal >/dev/null; done
  wait_for "Trace $id contains Order and Payment" 240 trace_has_services "$id"
  wait_for "Filebeat indexed log with Trace ID $id" 180 es_count 'filebeat-*' 'trace.id' "$id"
}
test9() { test8; test9extra; }

pull_all() {
  say 'Pulling tool images and Python base images'
  for project in prometheus node-exporter cadvisor mailpit uptime-kuma grafana elasticsearch kibana filebeat apm-server; do
    compose "$project" pull
  done
  docker pull python:3.12-alpine
  docker pull python:3.12-slim
  say 'Building both Checkout containers and the Order/Payment app'
  for project in checkout-metrics checkout-logging apm-demo; do
    compose "$project" build
  done
}
validate_all() {
  for project in "${PROJECTS[@]}"; do
    compose "$project" config --quiet
    printf '[OK] Compose syntax: %s\n' "$project"
  done
}
status_all() {
  for project in "${PROJECTS[@]}"; do
    say "$project"
    compose "$project" ps -a
  done
}
stop_all() {
  local i
  for ((i=${#PROJECTS[@]}-1;i>=0;i--)); do
    guard_project "${PROJECTS[i]}"
    compose "${PROJECTS[i]}" stop
  done
}
traffic() {
  say '15 normal + 15 failed requests over ~15 seconds'
  for _ in {1..15}; do
    curl -fsS --max-time 10 http://127.0.0.1:8082/checkout >/dev/null
    curl -sS --max-time 10 http://127.0.0.1:8082/checkout/fail >/dev/null
    sleep 1
  done
}
load() {
  say '80 slow requests, 8 concurrent clients, 4 worker slots (~40 seconds)'
  seq 1 80 | xargs -P 8 -I{} curl -fsS --max-time 20 -o /dev/null http://127.0.0.1:8082/checkout/slow
}

case "$1" in
  pull) pull_all ;;
  validate) validate_all ;;
  up)
    case "${2:-all}" in
      5) up5 ;;
      kuma) up_kuma ;;
      cadvisor) up_cadvisor ;;
      mailpit) up_mailpit ;;
      6|7) up6 ;;
      8) up8 ;;
      9) up9 ;;
      all) up6; up9 ;;
      *) die 'Use up 5, 6, 8, 9, kuma, cadvisor, mailpit or all.' ;;
    esac ;;
  test)
    case "${2:-all}" in
      5) test5 ;;
      kuma) test_kuma ;;
      cadvisor) test_cadvisor ;;
      mailpit) test_mailpit ;;
      6|7) test6 ;;
      8) test8 ;;
      9) test9 ;;
      all) test6; test9 ;;
      *) die 'Use test 5, 6, 8, 9, kuma, cadvisor, mailpit or all.' ;;
    esac ;;
  status) status_all ;;
  stop) [[ "${2:-all}" == all ]] || die 'Use stop all or docker compose stop in one project.'; stop_all ;;
  traffic) traffic ;;
  load) load ;;
  *) usage; die "Unknown command: $1" ;;
esac
