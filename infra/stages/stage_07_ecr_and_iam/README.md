# Stage 07: Container Registries (ECR) & IAM Roles

This stage is organized into two distinct parts:

```text
stage_07_ecr_and_iam/
|-- independent/   # RECOMMENDED: Pure ECR Repositories + ECS IAM Roles
`-- cumulative/    # INTEGRATED: Combined with previous stages (S3, KMS, DynamoDB, SQS, VPC, SGs)
```

---

## 1. Estimated Cost Breakdown

| Component | Billing Model | Hourly Cost (Estimated) |
|---|---|---|
| AWS IAM Roles & Policies | Always Free | **$0.00 / hour** |
| ECR Repositories Creation | Always Free | **$0.00 / hour** |
| ECR Image Storage (Free Tier) | First 500 MB / month free tier | **$0.00 / hour** |
| ECR Image Storage (Beyond Free Tier) | $0.10 / GB / month | ~$0.00014 / GB / hour |
| ECR Automated Vulnerability Scanning | Basic scan free | **$0.00 / hour** |
| **Total Independent Idle Cost** | | **$0.00 / hour** |

---

## 2. Part 1: Independent Mode (Recommended)
Deploy and learn Amazon ECR and AWS IAM task roles in **complete isolation**!
Contains zero VPC, zero S3, zero DynamoDB, zero KMS. Deploys in ~5 seconds!

```bash
cd infra/stages/stage_07_ecr_and_iam/independent
terraform init
terraform apply
```

### What It Deploys:
- `aws_ecr_repository.api` & `worker` (immutable tags, scan on push, force_delete enabled)
- `aws_ecr_lifecycle_policy` (keeps 10 most recent images)
- `aws_iam_role.ecs_execution` (Fargate agent role)
- `aws_iam_role.api_task` & `worker_task` (Application task roles)

### Clean Up:
```bash
terraform destroy
```

---

## 3. Part 2: Cumulative Mode
```bash
cd infra/stages/stage_07_ecr_and_iam/cumulative
terraform init
terraform apply
```
