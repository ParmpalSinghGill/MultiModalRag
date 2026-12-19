# Terraform & AWS Incremental Learning Curriculum

This curriculum allows you to learn **Terraform** and **AWS** side-by-side in small, incremental, hands-on stages.

Every stage is organized into **two modes**:
1. **`independent/` (Recommended for Quick Learning)**: Contains **ONLY** the resources strictly required to implement that specific component. It has **zero dependencies** on previous stages (e.g. Stage 5 deploys only the VPC without S3, DynamoDB, KMS, or SQS; Stage 6 deploys only Security Groups). Deploys in seconds with ultra-clean code!
2. **`cumulative/`**: Shows the complete integrated architecture as all components connect together into the production pipeline.

---

## Estimated Cost Per Hour Matrix

| Stage | Service(s) Learned | Independent Hourly Cost | Cumulative Hourly Cost | What Incurs Charges |
|---|---|---|---|---|
| **Stage 01** | S3 Basics | **$0.00 / hour** | **$0.00 / hour** | Storage only ($0.025/GB/mo). Testing with small files is $0.00. |
| **Stage 02** | KMS Encryption | **~$0.0014 / hour** | **~$0.0014 / hour** | KMS Customer Managed Key ($1.00/mo = $0.0014/hr). |
| **Stage 03** | DynamoDB Tables | **$0.00 / hour** | **~$0.0014 / hour** | Pay-per-request pricing ($0 when idle). First 25 GB storage free. |
| **Stage 04** | SQS Queues | **$0.00 / hour** | **~$0.0014 / hour** | First 1,000,000 requests/mo are free. $0 when idle. |
| **Stage 05** | VPC Networking | **$0.00 / hour** | **~$0.0014 / hour** | VPC, subnets, IGW, route tables, and S3/DynamoDB Gateway endpoints are **100% free**! |
| **Stage 06** | Security Groups | **$0.00 / hour** | **~$0.0014 / hour** | Security groups and rules have **$0.00** charge in AWS. |
| **Stage 07** | ECR & IAM Roles | **$0.00 / hour** | **~$0.0014 / hour** | IAM is free. First 500 MB ECR storage/mo is free. |
| **Stage 08** | ECS Fargate | **$0.00 / hour** (idle) | **~$0.0014 / hour** (idle) | ECS cluster & task defs are free. Fargate charges only while tasks run. |
| **Stage 09** | Step Functions & Pipe | **$0.00 / hour** (idle) | **~$0.0014 / hour** (idle) | 4,000 free state transitions/mo. $0 when idle. |
| **Stage 10** | Full Multi-Stack (Runtime) | N/A | **~$0.20 / hour** (running)<br>**~$0.0014 / hour** (stopped) | OpenSearch ($0.048/hr), NAT ($0.059/hr), ALB ($0.027/hr), ECS API ($0.062/hr). |

> [!TIP]
> **Check Costs in Any Directory with Infracost:**
> We have pre-installed `infracost` in your environment. You can check estimated cloud costs directly from your terminal:
> ```bash
> # 1. Authenticate with Infracost (free API key)
> infracost auth login
>
> # 2. Run cost breakdown for any stage
> cd infra/stages/stage_05_vpc_networking/independent
> infracost breakdown --path .
> ```

---

## Stages Overview

| Stage | Name | `independent/` (Isolated Learning) | `cumulative/` (Integrated) |
|---|---|---|---|
| **[Stage 01](stage_01_s3_basics/README.md)** | **S3 Basics** | Pure Secure S3 Bucket, versioning, AES256, TLS policy | Same as independent |
| **[Stage 02](stage_02_kms_encryption/README.md)** | **KMS Encryption** | Pure Customer Managed Key (CMK), alias, key policy | KMS + S3 Bucket encryption |
| **[Stage 03](stage_03_dynamodb/README.md)** | **DynamoDB Tables** | Pure NoSQL tables (`documents`, `control`), PITR, TTL | S3 + KMS + DynamoDB |
| **[Stage 04](stage_04_sqs_queues/README.md)** | **SQS Queues** | Pure SQS Ingestion Queue + Dead-Letter Queue (DLQ) | S3 + KMS + DynamoDB + SQS + notifications |
| **[Stage 05](stage_05_vpc_networking/README.md)** | **VPC Networking** | Pure VPC (`10.0.0.0/16`), 4 Subnets, IGW, Route Tables, Gateway Endpoints | S3 + KMS + DynamoDB + SQS + VPC |
| **[Stage 06](stage_06_security_groups/README.md)** | **Security Groups** | Minimal VPC + 7 Zero-Trust Security Groups & Ingress/Egress Rules | S3 + KMS + DynamoDB + SQS + VPC + Security Groups |
| **[Stage 07](stage_07_ecr_and_iam/README.md)** | **ECR & IAM Roles** | Pure Private ECR Repositories (API & Worker) + ECS IAM Task Roles | All previous + ECR + IAM |
| **[Stage 08](stage_08_ecs_fargate/README.md)** | **ECS Fargate** | Pure Serverless ECS Cluster + CloudWatch logs + Task Definitions (Parse & Index) | All previous + ECS |
| **[Stage 09](stage_09_step_functions/README.md)** | **Step Functions** | Pure Step Functions State Machine + EventBridge Pipe + SQS trigger | All previous + Step Functions pipeline |
| **[Stage 10](stage_10_full_rag_architecture/README.md)** | **Full Architecture** | The production multi-stack model (`bootstrap`, `foundation`, `runtime`) with OpenSearch, ALB, and `ragctl` | Full RAG System |
