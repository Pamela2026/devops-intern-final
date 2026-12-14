#!/usr/bin/env bash
# healthcheck.sh - assert that a URL answers HTTP 200.
# Usage: healthcheck.sh [URL]   (default: http://localhost:8080)
set -euo pipefail

url="${1:-http://localhost:8080}"

if ! command -v curl >/dev/null 2>&1; then
    echo "ERROR: curl is required but not installed" >&2
    exit 2
fi

# curl exits non-zero on connection failure; map that to status 000.
status="$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$url")" || status="000"

if [ "$status" = "200" ]; then
    echo "OK: $url returned HTTP $status"
    exit 0
fi

echo "FAIL: $url returned HTTP $status (expected 200)" >&2
exit 1
