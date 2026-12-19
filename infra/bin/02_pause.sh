#!/usr/bin/env bash
# Stage 3: Pause (Stop hourly-billed resources while preserving state & S3 snapshot)
# Usage: infra/bin/02_pause.sh [--yes] [--requeue-on-timeout]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
if [ -z "${AWS_ACCESS_KEY_ID:-}" ] && [ -z "${AWS_CONFIG_FILE:-}" ] && aws configure export-credentials --format process >/dev/null 2>&1; then
  _AWS_TMP_CFG="$(mktemp)"
  trap 'rm -f "${_AWS_TMP_CFG}"' EXIT
  printf '[default]\nregion = %s\ncredential_process = env -u AWS_CONFIG_FILE aws configure export-credentials --format process\n' "${AWS_REGION:-ap-southeast-2}" > "${_AWS_TMP_CFG}"
  export AWS_CONFIG_FILE="${_AWS_TMP_CFG}"
fi
echo "==> Pausing MultiFormat RAG (snapshotting OpenSearch to S3 and destroying runtime)..."
"${ROOT}/infra/bin/ragctl" stop "$@"
