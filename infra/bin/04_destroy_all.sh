#!/usr/bin/env bash
# Stage 6: Permanent Destroy All (runtime -> foundation -> bootstrap)
# Works whether you previously ran 02_pause.sh or only ran 01_initial_deploy.sh.
# Usage: infra/bin/04_destroy_all.sh [--yes]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TF_DIR="${ROOT}/infra/terraform"
BOOTSTRAP="${TF_DIR}/bootstrap"
FOUNDATION="${TF_DIR}/foundation"
RUNTIME="${TF_DIR}/runtime"
BACKEND_HCL="${TF_DIR}/backend.hcl"

if [ -z "${AWS_ACCESS_KEY_ID:-}" ] && [ -z "${AWS_CONFIG_FILE:-}" ] && aws configure export-credentials --format process >/dev/null 2>&1; then
  _AWS_TMP_CFG="$(mktemp)"
  trap 'rm -f "${_AWS_TMP_CFG}"' EXIT
  printf '[default]\nregion = %s\ncredential_process = env -u AWS_CONFIG_FILE aws configure export-credentials --format process\n' "${AWS_REGION:-ap-southeast-2}" > "${_AWS_TMP_CFG}"
  export AWS_CONFIG_FILE="${_AWS_TMP_CFG}"
fi

if [ "${1:-}" != "--yes" ]; then
  echo "WARNING: This will permanently delete ALL AWS resources (runtime, foundation, S3 data, and Terraform state)."
  read -r -p 'Type "destroy all" to continue: ' CONFIRM
  if [ "${CONFIRM}" != "destroy all" ]; then
    echo "Aborted."
    exit 1
  fi
fi

# Resolve state_bucket and region if backend.hcl exists
if [ -f "${BACKEND_HCL}" ]; then
  STATE_BUCKET="$(awk -F= '/^bucket/{gsub(/[ "]/,"",$2); print $2}' "${BACKEND_HCL}")"
  REGION="$(awk -F= '/^region/{gsub(/[ "]/,"",$2); print $2}' "${BACKEND_HCL}")"

  echo "==> [1/3] Checking and destroying runtime stack (if present)..."
  terraform -chdir="${RUNTIME}" init -input=false -reconfigure -backend-config="../backend.hcl" >/dev/null
  if [ -n "$(terraform -chdir="${RUNTIME}" state list 2>/dev/null)" ]; then
    TF_VAR_state_bucket="${STATE_BUCKET}" \
    TF_VAR_region="${REGION}" \
    terraform -chdir="${RUNTIME}" destroy -input=false -auto-approve
  else
    echo "    Runtime stack is already empty."
  fi

  echo "==> [2/3] Checking and destroying foundation stack (if present)..."
  terraform -chdir="${FOUNDATION}" init -input=false -reconfigure -backend-config="../backend.hcl" >/dev/null
  if [ -n "$(terraform -chdir="${FOUNDATION}" state list 2>/dev/null)" ]; then
    terraform -chdir="${FOUNDATION}" destroy -input=false -auto-approve
  else
    echo "    Foundation stack is already empty."
  fi
else
  echo "==> Skipping runtime and foundation (no infra/terraform/backend.hcl found)."
fi

echo "==> [3/3] Checking and destroying bootstrap stack (if present)..."
terraform -chdir="${BOOTSTRAP}" init -input=false >/dev/null
if [ -n "$(terraform -chdir="${BOOTSTRAP}" state list 2>/dev/null)" ]; then
  terraform -chdir="${BOOTSTRAP}" destroy -input=false -auto-approve
else
  echo "    Bootstrap stack is already empty."
fi

rm -f "${BACKEND_HCL}"
echo ""
echo "All AWS resources destroyed! Monthly ongoing cost is now \$0.00."
