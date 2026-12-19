#!/usr/bin/env bash
# Stage 4 (+ optional Stage 5 Code Update): Resume from saved state
# Usage:
#   infra/bin/03_resume.sh [--yes] [--ignore-snapshot]
#   infra/bin/03_resume.sh --update-code <new-image-tag>
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FOUNDATION="${ROOT}/infra/terraform/foundation"
TFVARS="${FOUNDATION}/terraform.tfvars"
RAGCTL="${ROOT}/infra/bin/ragctl"

if [ -z "${AWS_ACCESS_KEY_ID:-}" ] && [ -z "${AWS_CONFIG_FILE:-}" ] && aws configure export-credentials --format process >/dev/null 2>&1; then
  _AWS_TMP_CFG="$(mktemp)"
  trap 'rm -f "${_AWS_TMP_CFG}"' EXIT
  printf '[default]\nregion = %s\ncredential_process = env -u AWS_CONFIG_FILE aws configure export-credentials --format process\n' "${AWS_REGION:-ap-southeast-2}" > "${_AWS_TMP_CFG}"
  export AWS_CONFIG_FILE="${_AWS_TMP_CFG}"
fi

if [ "${1:-}" = "--update-code" ]; then
  NEW_TAG="${2:?usage: 03_resume.sh --update-code <new-image-tag>}"
  shift 2

  echo "==> [1/4] Building and pushing updated Docker images (tag: ${NEW_TAG})..."
  "${ROOT}/infra/bin/build-images" "${NEW_TAG}"

  echo "==> [2/4] Updating image_tag in foundation/terraform.tfvars..."
  python3 - "${TFVARS}" "${NEW_TAG}" <<'PY'
import re, sys
path, tag = sys.argv[1], sys.argv[2]
text = open(path).read()
text = re.sub(r'(?m)^image_tag\s*=.*$', f'image_tag    = "{tag}"', text)
open(path, "w").write(text)
PY

  echo "==> [3/4] Applying foundation stack with new task definitions..."
  terraform -chdir="${FOUNDATION}" apply -input=false -auto-approve

  OVERALL="$(python3 -c 'import json,subprocess,sys; print(json.loads(subprocess.check_output([sys.argv[1],"status","--json"]))["overall"])' "${RAGCTL}" 2>/dev/null || echo "UNKNOWN")"
  if [ "${OVERALL}" != "STOPPED" ]; then
    echo "==> Runtime is active (${OVERALL}); cycling runtime so API picks up new image..."
    "${RAGCTL}" stop --yes
  fi

  echo "==> [4/4] Starting runtime stack with updated code..."
  "${RAGCTL}" start --yes "$@"
  exit 0
fi

echo "==> Resuming MultiFormat RAG (restoring runtime & OpenSearch snapshot)..."
"${RAGCTL}" start "$@"
