#!/usr/bin/env bash
# sysinfo.sh - report the host environment.
# Note: "pipefail" is not in POSIX sh, so the shebang is bash; the rest is portable.
set -euo pipefail

echo "== Host report =="
echo "User:      $(id -un) (effective UID: $(id -u))"
echo "Hostname:  $(hostname)"
echo "Kernel:    $(uname -r)"
echo "Date:      $(date -u +%Y-%m-%dT%H:%M:%SZ)"

echo
echo "== Disk usage (human-readable) =="
df -h

echo
echo "== Memory usage =="
if command -v free >/dev/null 2>&1; then
    free -h
else
    grep -E '^(MemTotal|MemFree|MemAvailable)' /proc/meminfo
fi

echo
echo "== Docker daemon =="
if ! command -v docker >/dev/null 2>&1; then
    echo "Docker: not installed"
elif docker info >/dev/null 2>&1; then
    echo "Docker: running (server version $(docker version --format '{{.Server.Version}}'))"
else
    echo "Docker: installed but daemon not reachable"
fi
