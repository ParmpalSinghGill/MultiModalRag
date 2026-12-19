# Stage 08: ECS Fargate Cluster & Task Definitions (Serverless Containers)

Welcome to Stage 8! In this stage, we take everything from **Stages 1 through 7** and set up **Amazon Elastic Container Service (ECS)** on AWS Fargate without managing any underlying EC2 virtual machines.

---

## 1. What You Will Learn

### New Terraform Concepts
- **`resource "aws_ecs_cluster"`**: Creating a logical cluster namespace for containerized tasks.
- **`resource "aws_ecs_cluster_capacity_providers"`**: Configuring `FARGATE` and `FARGATE_SPOT` (spot instances run with up to a 70% discount from AWS!).
- **`resource "aws_ecs_task_definition"`**: Declaring CPU, memory, networking mode (`awsvpc`), and ephemeral storage requirements.
- **`container_definitions = jsonencode([...])`**: Specifying Docker images, environment variables, stop timeouts, and CloudWatch log streaming (`awslogs`).
- **`resource "aws_cloudwatch_log_group"`**: Providing log destinations with automated expiration retention (`retention_in_days = 30`).

### New AWS Concepts
- **AWS Fargate**: A serverless compute engine for containers. You pay only for the exact vCPU and memory seconds your tasks consume while executing, with **zero idle cost when tasks are stopped**.
- **Ephemeral Storage (`size_in_gib = 50`)**: Provides scratch disk space on the container instance for extracting and processing massive multi-gigabyte PDF, DOCX, and PPTX documents.
- **Separation of Task Responsibilities**:
  - `parse` Task (4 vCPU, 16 GB RAM): Runs IBM Docling to convert multi-format documents, extract tables, OCR text, and crop figures.
  - `index` Task (2 vCPU, 8 GB RAM): Generates multimodal embeddings and indexes chunks into OpenSearch.

---

## 2. File Structure

```text
stage_08_ecs_fargate/
|-- variables.tf  # Input parameters (image_tag, opensearch_index)
|-- main.tf       # Stages 1-7 + CloudWatch Logs + ECS Cluster + Parse & Index Task Definitions
|-- outputs.tf    # ECS Cluster Name/ARN, Task Definition ARNs, Log Group Name
`-- README.md     # This guide
```

---

## 3. How to Deploy & Verify (Step-by-Step)

### Step 1: Initialize
```bash
cd infra/stages/stage_08_ecs_fargate
terraform init
```

### Step 2: Review the Plan
```bash
terraform plan
```
> Notice: Terraform plans to add the CloudWatch log groups, the ECS cluster, capacity providers, and the 2 worker task definitions.

### Step 3: Apply
```bash
terraform apply
```
Type `yes` when prompted.

---

## 4. What to Check in the AWS Management Console

1. **Check ECS in AWS Console**:
   - Search for **Elastic Container Service (ECS)** -> **Clusters**.
   - Click the cluster `mfrag-dev`.
   - View the **Capacity providers** tab: Shows `FARGATE` and `FARGATE_SPOT`.
2. **Check Task Definitions**:
   - In the ECS left sidebar, click **Task definitions**.
   - You will see two families:
     - `mfrag-dev-parse` (Revision 1)
     - `mfrag-dev-index` (Revision 1)
   - Click `mfrag-dev-parse`: Notice 4 vCPU, 16 GB memory, 50 GB storage, awslogs logging, and the IAM execution and task roles attached.
3. **Check CloudWatch Logs**:
   - Search for **CloudWatch** -> **Log groups**.
   - You will see `/aws/ecs/mfrag-dev-worker` and `/aws/ecs/mfrag-dev-api` with 30-day retention.

---

## 5. Clean Up (Destroy)

When you are ready to move to **Stage 9**:
```bash
terraform destroy
```
Type `yes`.

Proceed to `../stage_09_step_functions`!
