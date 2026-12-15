# Loki log aggregation – setup record


## 1. Starting the stack

```bash
cd monitoring
docker compose up -d
docker compose ps
curl -s localhost:3100/ready        # expect: ready
```

Observed output:

![Compose services running](../docs/screenshots/monitoring-compose-services.png)
![Loki readiness endpoint response](../docs/screenshots/loki-readiness-response.png)

## 2. Label set applied (promtail-config.yaml)

| Label | Source | Example |
|---|---|---|
| `job` | `nomad_job` docker label (falls back to `docker`) | `nginx-app` |
| `container` | Docker container name | `nginx-app-<alloc>` |
| `nomad_alloc_id` | `nomad_alloc_id` docker label, set in the Nomad job's `labels` block | `3f1c...` |
| `service` | Compose service name (non-Nomad containers) | `grafana` |

Check labels with `curl -s localhost:3100/loki/api/v1/labels`:

![Loki labels API response](../docs/screenshots/loki-labels-api-response.png)

## 3. Generating traffic

```bash
PORT=29185   # dynamic port from `nomad alloc status`
for i in 1 2 3; do curl -s -o /dev/null localhost:$PORT/; done
for i in 1 2 3; do curl -s -o /dev/null localhost:$PORT/does-not-exist; done   # deliberate 404s
```

![Generated NGINX requests visible in Grafana Explore](../docs/screenshots/grafana-nginx-job-logs.png)
![Generated 404 responses visible in Grafana Explore](../docs/screenshots/grafana-404-response-query.png)

## 4. LogQL queries and results

Run in Grafana → Explore (http://localhost:3000, data source *Loki*).

1. All logs for the job: `{job="nginx-app"}`
2. Non-200 responses only (isolates the 404s):
   ``{job="nginx-app"} | pattern `<_> - <_> [<_>] "<method> <uri> <_>" <status> <_> "<_>" "<_>"` | status != "200"``
3. Simple alternative: `{job="nginx-app"} |~ "\" 404 "`
4. Rate of 404s: `sum(rate({job="nginx-app"} |~ "\" 404 " [1m]))`

Results:

![NGINX job logs in Grafana Explore](../docs/screenshots/grafana-nginx-job-logs.png)
![LogQL pattern query in Grafana Explore](../docs/screenshots/grafana-logql-query.png)
![404 response query in Grafana Explore](../docs/screenshots/grafana-404-response-query.png)
![404 response rate query in Grafana Explore](../docs/screenshots/grafana-404-rate-query.png)

## 5. Problems and fixes

| Problem | Cause | Fix |
|---|---|---|
| Promtail shows as unhealthy and its healthcheck reports `exec: "wget": executable file not found in $PATH` | The Promtail image does not include `wget` (or BusyBox), so the configured HTTP probe cannot run; this does not by itself mean Promtail failed to start | Remove the invalid Promtail healthcheck rather than relying on a missing utility. Confirm Promtail started and discovered containers with `docker logs monitoring-promtail-1`; verify ingestion in Grafana Explore |

![Promtail healthcheck failure caused by the missing wget utility](../docs/screenshots/promtail-missing-wget-healthcheck.png)
