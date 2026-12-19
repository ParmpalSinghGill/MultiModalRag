# Stage 06: Zero-Trust Security Groups (Micro-Segmentation)

Welcome to Stage 6! In this stage, we take everything from **Stage 1 through 5** and build a **zero-trust security perimeter** inside our VPC.

---

## 1. What You Will Learn

### New Terraform Concepts
- **`for_each` on Maps**: Creating multiple security groups in a single block (`for_each = local.security_groups`) with distinct names and descriptions.
- **Modern Separate Rule Resources**: Using `aws_vpc_security_group_ingress_rule` and `aws_vpc_security_group_egress_rule` instead of legacy inline rules. This eliminates Terraform cyclic dependency bugs and allows clean inter-referencing between security groups.
- **Transforming Flow Maps**: Iterating over `local.security_group_flows` to automatically generate both the egress rule on the source and the matching ingress rule on the destination.
- **`referenced_security_group_id`**: Instead of allowing broad IP addresses (CIDR blocks), AWS Security Groups allow you to reference another security group directly by ID. Only instances carrying that exact security group are permitted!

### New AWS Concepts
- **AWS Security Groups**: Stateful virtual firewalls that control inbound and outbound network traffic to AWS resources (EC2, ECS, Load Balancers, OpenSearch).
- **Least-Privilege Network Isolation**:
  - `vpc_link` can **only** talk to `alb` on port 80.
  - `alb` can **only** talk to `api` (FastAPI) on port 8000.
  - `api` and `worker` can **only** talk to `opensearch` on port 443.
  - `api` can **only** talk to `redis` on port 6379.
  - Nothing from the public internet can directly touch OpenSearch, Redis, or API tasks!

---

## 2. File Structure

```text
stage_06_security_groups/
|-- variables.tf  # Input parameters
|-- main.tf       # S3 + KMS + DynamoDB + SQS + VPC + 7 Security Groups & Traffic Rules
|-- outputs.tf    # VPC ID + Map of all Security Group IDs
`-- README.md     # This guide
```

---

## 3. How to Deploy & Verify (Step-by-Step)

### Step 1: Initialize
```bash
cd infra/stages/stage_06_security_groups
terraform init
```

### Step 2: Review the Plan
```bash
terraform plan
```
> Notice: Terraform plans to add 7 Security Groups and 16 standalone Ingress/Egress rules.

### Step 3: Apply
```bash
terraform apply
```
Type `yes` when prompted.

---

## 4. What to Check in the AWS Management Console

1. In the AWS Console, search for **EC2** -> click **Security Groups** (in the left navigation panel under Network & Security).
2. Filter the list by typing `mfrag-dev`:
   - You will see:
     - `mfrag-dev-vpc-link`
     - `mfrag-dev-alb`
     - `mfrag-dev-api`
     - `mfrag-dev-worker`
     - `mfrag-dev-opensearch`
     - `mfrag-dev-redis`
     - `mfrag-dev-ops`
3. Click `mfrag-dev-opensearch` -> **Inbound rules** tab:
   - Notice that the Source column shows the Security Group IDs of `mfrag-dev-api`, `mfrag-dev-worker`, and `mfrag-dev-ops` on port 443.
   - There are **no public IP addresses** (`0.0.0.0/0`) permitted!

---

## 5. Clean Up (Destroy)

When you are ready to move to **Stage 7**:
```bash
terraform destroy
```
Type `yes`.

Proceed to `../stage_07_ecr_and_iam`!
