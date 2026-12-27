#!/usr/bin/env bash

# AccuKnox DevOps Assessment
# Application Health Checker

set -u

url=${1:-}

# Validate the URL
if [[ $url != http://* && $url != https://* ]]; then
    echo "Usage: bash app_health.sh URL" >&2
    exit 2
fi

# Verify curl installation
if ! command -v curl >/dev/null; then
    echo "curl is required" >&2
    exit 2
fi

# Send HTTP request and capture response code
if ! code=$(curl -sS -o /dev/null -w '%{http_code}' \
    --connect-timeout 3 --max-time 10 -- "$url"); then
    echo "DOWN - request failed"
    exit 1
fi

# Evaluate application status
if [[ $code == 2?? ]]; then
    echo "UP - HTTP $code"
    exit 0
fi

echo "DOWN - HTTP $code"
exit 1
