# Stage 08: ECS Fargate Cluster & Task Definitions

This stage is organized into two distinct parts:

```text
stage_08_ecs_fargate/
|-- independent/   # RECOMMENDED: Serverless ECS Cluster + Task Definitions (Parse & Index)
`-- cumulative/    # INTEGRATED: Combined with all previous infrastructure
```

---

## 1. Estimated Cost Breakdown

| Component | Billing Model | Hourly Cost (Idle) | Hourly Cost (Running Tasks) |
|---|---|---|---|
| ECS Cluster Namespace | Always Free | **$0.00 / hour** | **$0.00 / hour** |
| Task Definitions (JSON config) | Always Free | **$0.00 / hour** | **$0.00 / hour** |
| CloudWatch Log Groups | First 5 GB / mo free | **$0.00 / hour** | $0.50 / GB ingested |
| Parse Task (4 vCPU, 16 GB RAM) | Pay-per-second while running | **$0.00 / hour** | ~$0.26 / hr (Spot: ~$0.08 / hr) |
| Index Task (2 vCPU, 8 GB RAM) | Pay-per-second while running | **$0.00 / hour** | ~$0.13 / hr (Spot: ~$0.04 / hr) |
| **Total Independent Idle Cost** | | **$0.00 / hour** | Charges occur only when tasks execute |

> [!NOTE]
> **Serverless Compute:** Unlike EC2 where you pay for idle virtual machines 24/7, AWS Fargate bills strictly per-second **only while containers are actively running**. When no documents are being ingested, your compute cost is exactly **$0.00**.

---

## 2. Part 1: Independent Mode (Recommended)
Learn serverless container sizing and task definitions in **complete isolation**!
Contains zero VPC, zero S3, zero DynamoDB, zero KMS. Deploys in ~10 seconds!

```bash
cd infra/stages/stage_08_ecs_fargate/independent
terraform init
terraform apply
```

### What It Deploys:
- `aws_ecs_cluster`: Serverless ECS cluster with Fargate & Fargate Spot capacity providers
- `aws_cloudwatch_log_group`: Log destination for container logs
- `aws_ecs_task_definition.parse`: Heavy CPU/memory task (4 vCPU, 16 GB RAM, 50 GB storage)
- `aws_ecs_task_definition.index`: Search indexer task (2 vCPU, 8 GB RAM, 50 GB storage)

### Clean Up:
```bash
terraform destroy
```

---

## 3. Part 2: Cumulative Mode
```bash
cd infra/stages/stage_08_ecs_fargate/cumulative
terraform init
terraform apply
```
