# AWS infrastructure and runtime controller

This directory deploys MultiFormat RAG to AWS and provides `ragctl`, which shuts down
hourly-billed infrastructure when you are not working and restores it later.

> For a detailed walkthrough of **where to upload documents**, **how data flows through S3 → SQS → Step Functions → Fargate → OpenSearch → Bedrock**, and **where state is stored**, see [PIPELINE_GUIDE.md](PIPELINE_GUIDE.md).

## Layout

| Path | Purpose |
|---|---|
| `terraform/bootstrap` | Terraform state bucket |
| `terraform/foundation` | Persistent, low-idle-cost resources, in their own state |
| `terraform/runtime` | Disposable, hourly-billed resources, in their own state |
| `controller/ragctl` | `start`, `stop` and `status` |
| `lambda/` | Workflow tasks, always-on API routes, in-VPC OpenSearch operations |
| `../services` | FastAPI service, ingestion worker and Dockerfiles |

```text
S3 raw/ -> SQS (+DLQ) -> EventBridge Pipe -> Step Functions Standard
                                               |- Fargate parse: Docling, chunks, figures -> S3
                                               `- Fargate index: embeddings -> OpenSearch
Client (SigV4) -> API Gateway -> Lambda: /documents, /jobs/{doc_id}, /status, 503 fallback
                              `-> VPC Link -> internal ALB -> FastAPI on Fargate -> OpenSearch, Bedrock, Redis
```

| Foundation: always kept | Runtime: deleted by `stop` |
|---|---|
| S3, DynamoDB, SQS and DLQ, KMS, Secrets Manager | OpenSearch domain |
| VPC, subnets, security groups, free S3/DynamoDB endpoints | NAT Gateway and Elastic IP |
| ECR, IAM, ECS cluster, worker task definitions | ALB, target group, listener |
| Step Functions, EventBridge Pipe, Lambda, API Gateway | ECS API service, autoscaling |
| CloudWatch logs and alarms, CloudTrail, Budgets | VPC Link, `/query` route, Redis |

### Who owns what

Terraform alone creates and deletes resources. `ragctl` uses Boto3 only for reads and
operational switches: the pipe's running state, the ECS desired count and the ingestion
gate. Terraform ignores those two resource attributes, so the tools cannot fight.

## Lifecycle scripts (`infra/bin/`)

For day-to-day learning and operation, four helper scripts wrap the manual Terraform and
`ragctl` commands below:

| Script | Stage Covered | Summary |
|---|---|---|
| `infra/bin/01_initial_deploy.sh [image-tag]` | **Stage 1: Initial Deploy** | Bootstraps state, deploys `foundation`, builds/pushes Docker images, and starts `runtime`. |
| `infra/bin/02_pause.sh [options]` | **Stage 3: Pause** | Snapshots OpenSearch to S3 and destroys `runtime` while keeping `foundation` and all data. |
| `infra/bin/03_resume.sh [options]` | **Stage 4/5: Resume & Code Update** | Restores `runtime` + OpenSearch snapshot; optionally rebuilds images and updates `foundation`. |
| `infra/bin/04_destroy_all.sh [--yes]` | **Stage 6: Destroy All** | Permanently deletes `runtime`, `foundation`, and `bootstrap` (\$0.00/mo ongoing cost). |

---

### 1. `01_initial_deploy.sh` — Initial Deploy & Start

```bash
./infra/bin/01_initial_deploy.sh [image-tag]
```

* **Arguments:**
  * `[image-tag]` *(optional, default: `2026-11-18-1`)* — Immutable Docker tag written to `foundation/terraform.tfvars` and pushed to ECR for both `api` and `worker` images.
* **What it creates, builds, and starts:**
  1. **Bootstrap (`infra/terraform/bootstrap`)**: Runs `terraform init` and `terraform apply -auto-approve` to create the Terraform remote-state S3 bucket (`mfrag-prod-tfstate-<account-id>`), and writes `infra/terraform/backend.hcl`.
  2. **Foundation Config (`infra/terraform/foundation/terraform.tfvars`)**: Copies `terraform.tfvars.example` if missing, and sets `state_bucket` and `image_tag`.
  3. **Foundation (`infra/terraform/foundation`)**: Runs `terraform init` and `terraform apply -auto-approve` to create persistent resources: S3 (`documents`, `backups`), DynamoDB (`documents`, `control`), SQS + DLQ, EventBridge Pipe, Step Functions, ECS cluster & worker task definitions, Lambdas, API Gateway, VPC/subnets/security groups/endpoints, ECR repositories, and KMS key.
  4. **Docker Images (`infra/bin/build-images`)**: Builds `services/Dockerfile.api` and `services/Dockerfile.worker` for `linux/amd64`, logs in to ECR, and pushes both images with `<image-tag>`.
  5. **Runtime (`infra/bin/ragctl start --yes`)**: Creates OpenSearch (`t3.small.search`), ALB, ECS Fargate API service, API Gateway VPC Link + `/query` route, and NAT Gateway / Redis (if enabled), initializes the OpenSearch index, and opens the ingestion gate + EventBridge Pipe.
  6. Prints the `documents_bucket` name and an `aws s3 cp` command to upload documents and trigger ingestion.

---

### 2. `02_pause.sh` — Pause (Save State & Stop Hourly Billing)

```bash
./infra/bin/02_pause.sh [--yes] [--dry-run] [--drain-timeout N] [--requeue-on-timeout]
```

* **Arguments** *(all forwarded to `ragctl stop`)*:
  * `--yes` — Skips the interactive `stop mfrag-prod` confirmation prompt.
  * `--dry-run` — Previews the stop plan without changing or deleting anything.
  * `--drain-timeout N` — Seconds to wait for running ingestion tasks to finish (default: `3600`).
  * `--requeue-on-timeout` — If active ingestion exceeds `--drain-timeout`, safely requeues in-flight executions back into SQS and stops them.
* **What it updates, saves, and destroys:**
  1. Closes the ingestion gate in DynamoDB and pauses the EventBridge Pipe (new S3 uploads wait safely in SQS).
  2. Drains running Step Functions executions and Fargate worker tasks.
  3. Takes an **OpenSearch snapshot** into the `backups` S3 bucket and verifies `SUCCESS`, zero failed shards, and all indices present.
  4. Writes a checksummed manifest (`latest.json`) to S3 with the snapshot ID and runtime state.
  5. Scales the ECS API service to `0` and runs `terraform destroy` **only on `infra/terraform/runtime`** (deleting OpenSearch, ALB, ECS API service, VPC Link, and NAT Gateway / Redis if enabled).
  6. **Preserves** `foundation` and `bootstrap` (S3 documents, S3 snapshots, DynamoDB tables, SQS queues, ECR images).

---

### 3. `03_resume.sh` — Resume from Saved State (+ Optional Code Update)

```bash
# Normal resume from the latest S3 snapshot:
./infra/bin/03_resume.sh [--yes] [--dry-run] [--ignore-snapshot] [--skip-reconcile]

# Rebuild app code, update foundation, and restart runtime:
./infra/bin/03_resume.sh --update-code <new-image-tag>
```

* **Arguments:**
  * `--update-code <new-image-tag>` — Triggers a full **code update** before resuming:
    1. Builds and pushes new `api` and `worker` Docker images with `<new-image-tag>` via `infra/bin/build-images`.
    2. Updates `image_tag` in `infra/terraform/foundation/terraform.tfvars`.
    3. Runs `terraform apply -auto-approve` on `foundation` to register new ECS task definitions.
    4. Checks `ragctl status --json`: if `runtime` is currently active, runs `ragctl stop --yes` first so the API service cleanly switches to the new image.
    5. Runs `ragctl start --yes` to bring `runtime` up on the updated code.
  * `--yes` — Skips confirmation prompts.
  * `--dry-run` — Previews what `ragctl start` would restore/create without making changes.
  * `--ignore-snapshot` — Creates an empty OpenSearch index and re-indexes all documents from S3 instead of restoring the snapshot.
  * `--skip-reconcile` — Skips scanning S3 `raw/` for documents without a recorded DynamoDB outcome.
* **What it creates, restores, and resumes:**
  1. Validates ECR images, service-linked role, and the latest S3 snapshot/manifest.
  2. Runs `terraform apply` on `infra/terraform/runtime` to recreate OpenSearch, ALB, ECS API service, VPC Link, and NAT Gateway / Redis (if enabled).
  3. **Restores the OpenSearch index** from the verified S3 snapshot and checks document counts.
  4. **Reconciles S3 `raw/` vs. DynamoDB**, re-queuing any documents uploaded while paused (or whose SQS messages expired).
  5. Opens the ingestion gate and resumes the EventBridge Pipe.

---

### 4. `04_destroy_all.sh` — Permanent Destroy All

```bash
./infra/bin/04_destroy_all.sh [--yes]
```

* **Arguments:**
  * `--yes` — Skips the interactive `Type "destroy all" to continue` confirmation prompt.
* **Works directly after `01_initial_deploy.sh`** without needing `02_pause.sh` or `03_resume.sh` first.
* **What it destroys (in order):**
  1. **Runtime (`infra/terraform/runtime`)**: If `backend.hcl` exists and `runtime` has resources in state, runs `terraform destroy -auto-approve` directly (skipping the slow OpenSearch snapshot since everything is being deleted).
  2. **Foundation (`infra/terraform/foundation`)**: If `foundation` has resources in state, runs `terraform destroy -auto-approve` — deleting S3 buckets (`force_destroy = true`), DynamoDB tables, ECR repositories (`force_delete = true`), SQS queues, Step Functions, EventBridge Pipe, Lambdas, API Gateway, VPC, and scheduling the KMS key for deletion (`7` days, billing stops immediately).
  3. **Bootstrap (`infra/terraform/bootstrap`)**: Runs `terraform destroy -auto-approve` to delete the Terraform state S3 bucket (`force_destroy = true`).
  4. Removes `infra/terraform/backend.hcl` so the next `01_initial_deploy.sh` starts completely clean. Ongoing AWS cost is **\$0.00/month**.

## First deployment (manual steps)

Requires Terraform 1.10+, AWS CLI, Docker, Python 3.10+ with `boto3`, and administrator
credentials for the bootstrap and foundation stacks.

```bash
# 1. State bucket
terraform -chdir=infra/terraform/bootstrap init
terraform -chdir=infra/terraform/bootstrap apply
terraform -chdir=infra/terraform/bootstrap output -raw backend_config > infra/terraform/backend.hcl

# 2. Foundation. Edit terraform.tfvars first.
cp infra/terraform/foundation/terraform.tfvars.example infra/terraform/foundation/terraform.tfvars
terraform -chdir=infra/terraform/foundation init -backend-config=../backend.hcl
terraform -chdir=infra/terraform/foundation apply

# 3. Images, using the same image_tag as terraform.tfvars
infra/bin/build-images 2026-11-18-1

# 4. Start the runtime
infra/bin/ragctl start

# 5. Copy existing documents. They queue and process automatically.
aws s3 sync s3://<existing-bucket>/raw/ s3://<documents-bucket>/raw/
```

Enable access to your chosen models in Amazon Bedrock before querying. The existing
bucket is not modified. For day-to-day use, point `AWS_PROFILE` at a profile that assumes
the `controller_role_arn` output.

To deploy a new image, build it with a new tag, set `image_tag`, apply the foundation
stack, then run `ragctl stop` and `ragctl start`.

## Daily use

```bash
infra/bin/ragctl status            # add --json for automation
infra/bin/ragctl stop --dry-run
infra/bin/ragctl stop              # asks you to type: stop mfrag-prod
infra/bin/ragctl start --dry-run
infra/bin/ragctl start
```

| Option | Effect |
|---|---|
| `--yes` | Skips typed confirmation for automation |
| `stop --drain-timeout N` | Seconds to wait for active ingestion (default 3600) |
| `stop --requeue-on-timeout` | After the timeout, requeues active work, then stops it |
| `start --ignore-snapshot` | Creates an empty index and re-indexes from S3 |
| `start --skip-reconcile` | Skips the S3 scan for documents without an outcome |

Every command is safe to repeat. After any failure or Ctrl-C, fix the cause and run the
same command: it resumes and checks real AWS state before each step. Logs are written to
`controller/logs/`, and each step is recorded in the DynamoDB control table for 90 days.

## What protects your data

- `stop` deletes OpenSearch only after a snapshot reaches `SUCCESS`, has no failed shards,
  contains every index, has its files in S3, and its manifest passes read-back.
- A domain that never passed `start` verification is not snapshotted, so a partial restore
  cannot replace a good backup.
- `start` refuses a corrupt or incomplete backup before creating billed resources. It
  creates an empty index only if no backup exists or you pass `--ignore-snapshot`.
- Terraform plans are rejected if they touch any resource type outside the runtime list,
  or would replace OpenSearch outside `stop`.
- Bucket policies deny object deletion under `raw/`, `processed/`, `figures/`,
  `infrastructure-state/` and `opensearch-snapshots/`. Only principals you list, and the
  snapshot role inside its own repository, are exempt.
- DynamoDB keeps point-in-time recovery enabled (`prevent_destroy` and
  `deletion_protection_enabled` are disabled so `04_destroy_all.sh` can tear down
  the learning environment cleanly; re-enable them for production).

Queued messages expire after 14 days, and an alarm fires at 10 days. `start` still recovers
expired work by comparing `raw/` with the job table.

## Cost controls

Check current prices for your region; these items drive the bill.

- While running: OpenSearch, NAT Gateway and its public IP, ALB, the API task, and Redis
  if enabled. Ingestion tasks bill only while processing and use Fargate Spot by default.
- While stopped: mainly the KMS key, one secret, CloudWatch alarms and stored data.
- `enable_nat_gateway = false` removes the NAT Gateway. Tasks then use public IPs, with
  security groups that allow no inbound internet traffic.
- `t3.small.search` is the low-cost default. AWS does not recommend T3 for production, so
  choose a larger type and two or more instances in `runtime/terraform.tfvars` when needed.
- Set `enable_cloudtrail = false` if the account already has a management-event trail.

## API

All routes require IAM SigV4. Attach the `api_consumer_policy_arn` output to callers.

| Route | Available while stopped | Purpose |
|---|---|---|
| `POST /documents` | Returns 503 | Returns a presigned upload URL |
| `GET /jobs/{doc_id}` | Yes | Ingestion status |
| `GET /status` | Yes | Platform state |
| `POST /query` | Returns 503 | RAG answer with signed figure links |

## Tests

```bash
pip install pytest boto3
PYTHONPATH=infra/controller python -m pytest infra/controller/tests

terraform -chdir=infra/terraform/foundation init -backend=false
terraform -chdir=infra/terraform/foundation test
terraform -chdir=infra/terraform/runtime init -backend=false
terraform -chdir=infra/terraform/runtime test
```
