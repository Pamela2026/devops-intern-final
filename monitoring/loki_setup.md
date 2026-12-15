# Loki log aggregation – setup record


## 1. Starting the stack

```bash
cd monitoring
docker compose up -d
docker compose ps
curl -s localhost:3100/ready        # expect: ready
```

Observed output:

```text
TODO: paste `docker compose ps` and the /ready output
```

## 2. Label set applied (promtail-config.yaml)

| Label | Source | Example |
|---|---|---|
| `job` | `nomad_job` docker label (falls back to `docker`) | `nginx-app` |
| `container` | Docker container name | `nginx-app-<alloc>` |
| `nomad_alloc_id` | `nomad_alloc_id` docker label, set in the Nomad job's `labels` block | `3f1c...` |
| `service` | Compose service name (non-Nomad containers) | `grafana` |

Check labels: `curl -s localhost:3100/loki/api/v1/labels`

```text
TODO: paste output
```

## 3. Generating traffic

```bash
PORT=29185   # dynamic port from `nomad alloc status`
for i in 1 2 3; do curl -s -o /dev/null localhost:$PORT/; done
for i in 1 2 3; do curl -s -o /dev/null localhost:$PORT/does-not-exist; done   # deliberate 404s
```

## 4. LogQL queries and results

Run in Grafana → Explore (http://localhost:3000, data source *Loki*).

1. All logs for the job: `{job="nginx-app"}`
2. Non-200 responses only (isolates the 404s):
   ``{job="nginx-app"} | pattern `<_> - <_> [<_>] "<method> <uri> <_>" <status> <_> "<_>" "<_>"` | status != "200"``
3. Simple alternative: `{job="nginx-app"} |~ "\" 404 "`
4. Rate of 404s: `sum(rate({job="nginx-app"} |~ "\" 404 " [1m]))`

Results:

```text
TODO: paste/describe results per query
```

Screenshot: `docs/screenshots/grafana-explore.png`

![Grafana Explore](../docs/screenshots/grafana-explore.png)

## 5. Problems and fixes

| Problem | Cause | Fix |
|---|---|---|
| TODO | TODO | TODO |
| Promtail shows as unhealthy and its healthcheck reports `exec: "wget": executable file not found in $PATH` | The Promtail image does not include `wget` (or BusyBox), so the configured HTTP probe cannot run; this does not by itself mean Promtail failed to start | Remove the invalid Promtail healthcheck rather than relying on a missing utility. Confirm Promtail started and discovered containers with `docker logs monitoring-promtail-1`; verify ingestion in Grafana Explore |

Possible issues to watch for: no streams appear (Promtail cannot read `/var/run/docker.sock`, or the container started before Promtail's 5s refresh); `permission denied` on the socket; Loki rejecting logs as "too old" (clock/`reject_old_samples_max_age`); Nomad container not labelled because the job was run before the `labels` block was added.
