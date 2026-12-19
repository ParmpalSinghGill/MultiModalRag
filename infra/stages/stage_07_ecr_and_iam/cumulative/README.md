# Stage 07: Container Registries (ECR) & Granular IAM Task Roles

Welcome to Stage 7! In this stage, we take everything from **Stages 1 through 6** and add **Amazon Elastic Container Registry (ECR)** and fine-grained **AWS IAM Roles** for our container workloads.

---

## 1. What You Will Learn

### New Terraform Concepts
- **`resource "aws_ecr_repository"`**: Declaring managed private Docker registries in AWS.
- **`resource "aws_ecr_lifecycle_policy"`**: Enforcing retention rules (e.g., automatically expiring images beyond the 10 newest images to avoid storage bloat).
- **`resource "aws_iam_role"` & `aws_iam_role_policy"`**: Constructing least-privilege IAM roles and inline policies using Terraform `data "aws_iam_policy_document"` blocks.
- **Task Execution Role vs Task Role**:
  - `aws_iam_role.ecs_execution`: Given to the **AWS Fargate infrastructure agent** to pull your Docker images from ECR and send logs to CloudWatch.
  - `aws_iam_role.api_task` & `aws_iam_role.worker_task`: Given to **your Python application code** running inside the container (Bedrock LLM invocations, S3 read/write, DynamoDB queries).

### New AWS Concepts
- **Amazon ECR (Elastic Container Registry)**: High-performance, secure Docker registry integrated with IAM.
  - `image_tag_mutability = "IMMUTABLE"` guarantees that once a version tag (e.g. `2026-11-18-1`) is published, it cannot be accidentally replaced or modified.
  - `image_scanning_configuration`: Automatically scans container images for CVE vulnerabilities upon push.
- **IAM SigV4 & Least Privilege**: The container application does **not need hardcoded AWS API keys or passwords**. AWS Fargate securely injects temporary credentials into the container environment through the assigned Task Role.

---

## 2. File Structure

```text
stage_07_ecr_and_iam/
|-- variables.tf  # Input parameters
|-- main.tf       # Stages 1-6 + ECR (API & Worker) + IAM Roles (Execution, API Task, Worker Task)
|-- outputs.tf    # ECR Repository URLs, IAM Role ARNs
`-- README.md     # This guide
```

---

## 3. How to Deploy & Verify (Step-by-Step)

### Step 1: Initialize
```bash
cd infra/stages/stage_07_ecr_and_iam
terraform init
```

### Step 2: Review the Plan
```bash
terraform plan
```
> Notice: Terraform plans to add 2 ECR repositories, 2 ECR lifecycle policies, 3 IAM roles, and their policies.

### Step 3: Apply
```bash
terraform apply
```
Type `yes` when prompted.

---

## 4. What to Check in the AWS Management Console

1. **Check ECR in AWS Console**:
   - Search for **Elastic Container Registry (ECR)** -> **Repositories**.
   - You will see two private repositories:
     - `mfrag-dev/api`
     - `mfrag-dev/worker`
   - Click either repository -> click **Lifecycle Policy**: Notice the rule set to keep the 10 most recent images.
2. **Check IAM Roles**:
   - In AWS Console, search for **IAM** -> **Roles**.
   - Filter by `mfrag-dev`:
     - `mfrag-dev-ecs-execution`: Trust relationship with `ecs-tasks.amazonaws.com`.
     - `mfrag-dev-api-task`: Policy grants `bedrock:InvokeModel`, S3 read, DynamoDB query.
     - `mfrag-dev-worker-task`: Policy grants S3 read/write, DynamoDB update, Bedrock embeddings.

---

## 5. Clean Up (Destroy)

When you are ready to move to **Stage 8**:
```bash
terraform destroy
```
Type `yes`.

Proceed to `../stage_08_ecs_fargate`!
