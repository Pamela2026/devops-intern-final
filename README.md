[![CI](https://github.com/pamela2026/devops-intern-final/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/pamela2026/devops-intern-final/actions/workflows/ci.yml)

# devops-intern-final

**Author:** Pamela Patrick  **Submission date:** 2026-12-13  **Release:** v1.0.0

An end-to-end pipeline for a containerised NGINX site: Git → GitHub Actions CI → GHCR → HashiCorp Nomad (+ Consul) → Grafana Loki.

## Architecture

```text
 developer ──push/PR──▶ GitHub repo ──▶ GitHub Actions
                                         lint ▶ build ▶ test ▶ publish (main only)
                                                                  │
                                                                  ▼
                                                    ghcr.io/Pamela2026/devops-intern-final:<sha>
                                                                  │ docker pull
                                                                  ▼
                       Consul ◀─ service+health check ─ Nomad job (nginx-app, docker driver)
                                                                  │ container stdout/stderr
                                                                  ▼
                                      Promtail (docker_sd) ──▶ Loki ──▶ Grafana Explore
```

1. CI lints, builds, tests and publishes the image, tagged with the commit SHA and `latest`.
2. Nomad deploys the **SHA tag** (never `latest`) with a rolling update and auto-revert.
3. Consul registers the service and polls `/healthz`.
4. Promtail discovers containers through the Docker socket, labels them, and ships logs to Loki.

## Prerequisites (pinned versions)

| Tool | Version tested |
|---|---|
| Docker Engine | 29.1.3 |
| Nomad | 2.1.1 |
| Consul | 2.1.1 |
| ShellCheck | 0.10.0 |
| Docker Compose plugin | v2.29+ |
| OS | Linux or WSL2 (Nomad's docker driver needs Linux) |


## Quick Start (clone → running app)

```bash
git clone https://github.com/Pamela2026/devops-intern-final.git && cd devops-intern-final
docker build --build-arg BUILD_SHA=$(git rev-parse --short HEAD) -t devops-intern-final:local app/
docker run -d --name web -p 8080:8080 devops-intern-final:local
./scripts/healthcheck.sh http://localhost:8080/healthz
curl -i localhost:8080/
```

To also run Nomad and Loki:

```bash
consul agent -dev &                      # terminal 1
nomad agent -dev &                       # terminal 2
export TAG=<published-commit-sha>
nomad job run -var="image=ghcr.io/pamela2026/devops-intern-final" -var="image_tag=$TAG" nomad/nginx-app.nomad.hcl
(cd monitoring && docker compose up -d)
```

---

## Task 1 – Source control

* Branching: work on `feature/*` branches, merged to `main` via PR.
* Conventional commits (`feat:`, `fix:`, `docs:`, `ci:`).
* Tag `v1.0.0` marks the final state.

![Commit history](docs/screenshots/git-commit-history.png)

## Task 2 – Linux scripting

Both scripts use `#!/usr/bin/env bash` with `set -euo pipefail` (`pipefail` is not in POSIX sh, so bash is declared explicitly; the constructs used are otherwise portable). Executable bit is stored in Git:

```bash
git ls-files --stage scripts/    # expect mode 100755
shellcheck scripts/*.sh          # no output = clean
```

![ShellCheck validation](docs/screenshots/shellcheck-validation.png)

`sysinfo.sh` sample output:

![sysinfo.sh output](docs/screenshots/sysinfo-output.png)

Successful `healthcheck.sh` run (exit 0):

![Successful healthcheck.sh output](docs/screenshots/healthcheck-success.png)

If the endpoint is unreachable or returns a non-200 status, `healthcheck.sh` prints a failure message and exits with status 1.

## Task 3 – Containerisation

Design choices:

* `nginx:1.27-alpine-slim` – pinned tag, small base (keeps the image well under 60 MB).
* Custom `nginx.conf`: port 8080, `/healthz` returns 200, pid and temp paths in `/tmp`, logs to stdout/stderr.
* `USER nginx` (non-root), `EXPOSE 8080`, `HEALTHCHECK` using busybox `wget`.
* `BUILD_SHA` build arg is substituted into `index.html` and into an `X-Build-SHA` response header.

```bash
docker build --build-arg BUILD_SHA=$(git rev-parse --short HEAD) -t devops-intern-final:local app/
docker run -d --name web -p 8080:8080 devops-intern-final:local
docker images devops-intern-final
curl -i localhost:8080/
curl -i localhost:8080/healthz
docker exec web id        # shows non-root uid
```

![Locally served static site](docs/screenshots/app-static-site.png)
![Built local Docker image](docs/screenshots/local-docker-image.png)

## Task 4 – CI

`.github/workflows/ci.yml`, triggers: push and pull_request on `main`.

| Job | What it does |
|---|---|
| lint | ShellCheck on `scripts/`, Hadolint on `app/Dockerfile` |
| build | `docker build --build-arg BUILD_SHA=${{ github.sha }}`, image passed on as an artifact |
| test | starts container, waits for `/healthz`, runs `scripts/healthcheck.sh`; fails the pipeline otherwise |
| publish | push to `main` only; pushes `ghcr.io/<owner>/devops-intern-final:<sha>` and `:latest` |

Security: actions pinned to major versions; workflow default `contents: read`; only `publish` gets `packages: write`; authentication uses the built-in `GITHUB_TOKEN` (no stored credentials).

After the first publish, set the package visibility to **Public** (GitHub → Packages → Package settings) so Nomad can pull it without credentials.

## Task 5 – Nomad

```bash
export TAG=<full commit sha from GHCR>
nomad job validate -var image_tag=$TAG nomad/nginx-app.nomad.hcl
nomad job plan     -var image_tag=$TAG nomad/nginx-app.nomad.hcl
nomad job run      -var image_tag=$TAG nomad/nginx-app.nomad.hcl
nomad job status nginx-app
```

Evidence:

* [Nomad job validation](docs/screenshots/nomad-job-validation.png)
* [Successful deployment command output](docs/screenshots/nomad-deployment-success-terminal.png)
* [Healthy Nomad job in the UI](docs/screenshots/nomad-job-healthy-ui.png)
* [Allocation status](docs/screenshots/nomad-allocation-status.png)
* [Failed deployment and auto-revert example](docs/screenshots/nomad-deployment-auto-revert-failure.png)
* [Task failure event example](docs/screenshots/nomad-task-failure-events.png)
* [Consul service list](docs/screenshots/consul-services.png) and [service health](docs/screenshots/consul-service-health.png)

## Task 6 – Loki

See [`monitoring/loki_setup.md`](monitoring/loki_setup.md) for the full record.

```bash
cd monitoring && docker compose up -d
```

Labels: `job`, `container`, `nomad_alloc_id`, `service`. Example query isolating NGINX non-200 responses:

```logql
{job="nginx-app"} | pattern `<_> - <_> [<_>] "<method> <uri> <_>" <status> <_> "<_>" "<_>"` | status != "200"
```

See the [Loki setup record](monitoring/loki_setup.md) for screenshots of Grafana queries, Loki readiness, label discovery, and the running Compose stack.

## Troubleshooting


| # | Symptom | Cause | Fix |
|---|---|---|---|
| 1 | Docker reports an invalid repository `repository name must be lowercase` | GitHub username has capitals | Use lowercase image path (metadata-action does this in CI) |
| 2 | Docker reports an invalid image reference with the image repository repeated, e.g. `ghcr.io/...:ghcr.io/...:<sha>` | `image_tag` was set to a full image reference, but the job already combines it with `image` as `${var.image}:${var.image_tag}` | Set `TAG` to only the published commit SHA (for example, `git rev-parse HEAD`) and pass the repository separately with `-var="image=ghcr.io/pamela2026/devops-intern-final"` |

## Known Limitations

* Single-node Nomad/Consul in `-dev` mode: no ACLs, TLS or persistence.
* Grafana runs with anonymous admin access and Loki with auth disabled – lab only.
* Loki uses local filesystem storage with no retention policy.
* The image is `latest`-tagged in GHCR for convenience, but deployments use the SHA tag.
* `pipefail` makes the scripts bash-specific rather than strictly POSIX sh.
* No image vulnerability scanning (e.g. Trivy), no image signing, no automated Nomad deploy from CI.
* CI build jobs are not yet scoped to relevant file or path changes, so documentation-only commits and pull requests still trigger the full pipeline.
* With more time: add Trivy to CI, scope build jobs to relevant commits/PRs, deploy from CI to Nomad, add Loki retention and alerting, run Nomad in a proper multi-node setup.
