#!/usr/bin/env bash
# Stage 1: Initial Setup & Start
# Usage: infra/bin/01_initial_deploy.sh [image-tag]
# Bootstraps Terraform state, deploys foundation, builds/pushes Docker images,
# and starts the runtime stack (OpenSearch, ALB, ECS API) ready for documents.
set -euo pipefail

TAG="${1:-2026-11-18-1}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TF_DIR="${ROOT}/infra/terraform"
BOOTSTRAP="${TF_DIR}/bootstrap"
FOUNDATION="${TF_DIR}/foundation"
BACKEND_HCL="${TF_DIR}/backend.hcl"
TFVARS="${FOUNDATION}/terraform.tfvars"

for cmd in terraform aws docker python3; do
  if ! command -v "${cmd}" >/dev/null 2>&1; then
    echo "Error: '${cmd}' is required on PATH." >&2
    exit 1
  fi
done

if [ -z "${AWS_ACCESS_KEY_ID:-}" ] && [ -z "${AWS_CONFIG_FILE:-}" ] && aws configure export-credentials --format process >/dev/null 2>&1; then
  _AWS_TMP_CFG="$(mktemp)"
  trap 'rm -f "${_AWS_TMP_CFG}"' EXIT
  printf '[default]\nregion = %s\ncredential_process = env -u AWS_CONFIG_FILE aws configure export-credentials --format process\n' "${AWS_REGION:-ap-southeast-2}" > "${_AWS_TMP_CFG}"
  export AWS_CONFIG_FILE="${_AWS_TMP_CFG}"
fi

echo "==> [1/5] Deploying bootstrap stack (Terraform state bucket)..."
terraform -chdir="${BOOTSTRAP}" init -input=false
terraform -chdir="${BOOTSTRAP}" apply -input=false -auto-approve
terraform -chdir="${BOOTSTRAP}" output -raw backend_config > "${BACKEND_HCL}"
STATE_BUCKET="$(terraform -chdir="${BOOTSTRAP}" output -raw state_bucket)"

echo "==> [2/5] Preparing foundation terraform.tfvars..."
if [ ! -f "${TFVARS}" ]; then
  cp "${FOUNDATION}/terraform.tfvars.example" "${TFVARS}"
fi

NEED_OS_SLR="false"
if ! aws iam get-role --role-name AWSServiceRoleForAmazonOpenSearchService >/dev/null 2>&1; then
  NEED_OS_SLR="true"
elif terraform -chdir="${FOUNDATION}" state list 2>/dev/null | grep -q "aws_iam_service_linked_role.opensearch"; then
  NEED_OS_SLR="true"
fi

python3 - "${TFVARS}" "${STATE_BUCKET}" "${TAG}" "${NEED_OS_SLR}" <<'PY'
import re, sys
path, bucket, tag, need_slr = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
text = open(path).read()
text = re.sub(r'(?m)^state_bucket\s*=.*$', f'state_bucket = "{bucket}"', text)
text = re.sub(r'(?m)^image_tag\s*=.*$', f'image_tag    = "{tag}"', text)
text = re.sub(r'(?m)^create_opensearch_service_linked_role\s*=.*$', f'create_opensearch_service_linked_role = {need_slr}', text)
open(path, "w").write(text)
PY

echo "==> [3/5] Deploying foundation stack (S3, DynamoDB, VPC, SQS, Step Functions, ECR)..."
terraform -chdir="${FOUNDATION}" init -input=false -reconfigure -backend-config="../backend.hcl"
terraform -chdir="${FOUNDATION}" apply -input=false -auto-approve

echo "==> [4/5] Building and pushing Docker images (tag: ${TAG})..."
"${ROOT}/infra/bin/build-images" "${TAG}"

echo "==> [5/5] Starting runtime stack (OpenSearch, ALB, ECS API)..."
"${ROOT}/infra/bin/ragctl" start --yes

DOCS_BUCKET="$(terraform -chdir="${FOUNDATION}" output -raw documents_bucket)"
REGION="$(terraform -chdir="${FOUNDATION}" output -raw region)"
echo ""
echo "=================================================================="
echo "Deployment complete! System is RUNNING."
echo "Upload documents to trigger ingestion:"
echo "  aws s3 cp <local-file.pdf> s3://${DOCS_BUCKET}/raw/<file.pdf> --region ${REGION}"
echo ""
echo "When done for the day:"
echo "  infra/bin/02_pause.sh       # Snapshot & stop hourly resources"
echo "  infra/bin/04_destroy_all.sh # Or permanently delete everything"
echo "=================================================================="
