# Stage 05: VPC Networking (Subnets, Routing & Gateway Endpoints)

Welcome to Stage 5! In this stage, we take everything from **Stage 1** (S3), **Stage 2** (KMS), **Stage 3** (DynamoDB), and **Stage 4** (SQS) and construct our **Amazon VPC (Virtual Private Cloud)** network.

> [!NOTE]
> Every networking resource created in this stage (VPC, Subnets, Route Tables, Internet Gateway, and S3/DynamoDB Gateway Endpoints) has **$0.00 hourly idle cost** from AWS! The hourly-billed components (NAT Gateway) belong to the runtime layer.

---

## 1. What You Will Learn

### New Terraform Concepts
- **`cidrsubnet(prefix, newbits, netnum)`**: Built-in Terraform function that splits a larger CIDR block (like `10.0.0.0/16`) into smaller subnets (like `10.0.0.0/20`, `10.0.16.0/20`, `10.0.128.0/20`) mathematically without manual calculation mistakes.
- **`count` & Splat Expressions (`[*]` in outputs)**: How to deploy multiple identical subnets across different Availability Zones cleanly.
- **`data "aws_availability_zones"`**: Programmatically queries which Availability Zones (e.g. `us-east-1a`, `us-east-1b`) are currently operational in your region.

### New AWS Concepts
- **Amazon VPC (Virtual Private Cloud)**: An isolated virtual network dedicated to your AWS account.
- **Public Subnets**: Subnets with direct routing to an **Internet Gateway (IGW)**. Used for public load balancers or NAT gateways.
- **Private Subnets**: Subnets with no direct route to the Internet Gateway. Your databases (OpenSearch) and container tasks run here safely shielded from external internet scanning.
- **VPC Gateway Endpoints (`s3` and `dynamodb`)**: AWS provides private internal routes to S3 and DynamoDB that are **completely free** and never travel over the public internet or billable NAT gateways.

---

## 2. File Structure

```text
stage_05_vpc_networking/
|-- variables.tf  # Input parameters (adds vpc_cidr = "10.0.0.0/16")
|-- main.tf       # KMS + S3 + DynamoDB + SQS + VPC, Subnets, Route Tables & VPC Endpoints
|-- outputs.tf    # VPC ID, Subnet IDs, Route Table IDs, Endpoint IDs
`-- README.md     # This guide
```

---

## 3. How to Deploy & Verify (Step-by-Step)

### Step 1: Initialize
```bash
cd infra/stages/stage_05_vpc_networking
terraform init
```

### Step 2: Review the Plan
```bash
terraform plan
```
> Notice: Terraform plans to add the VPC, 4 subnets (2 public, 2 private), Internet Gateway, 2 route tables, 4 associations, and 2 Gateway endpoints.

### Step 3: Apply
```bash
terraform apply
```
Type `yes` when prompted.

---

## 4. What to Check in the AWS Management Console

1. **Check the VPC Resource Map**:
   - In the AWS Console, search for **VPC** -> click **Your VPCs**.
   - Click the VPC named `mfrag-dev`.
   - Scroll down to the **Resource map** tab: AWS draws a live visual diagram showing:
     - `VPC` -> `Subnets` -> `Route tables` -> `Network connections (IGW & Endpoints)`!
2. **Check Endpoints**:
   - In the VPC left sidebar, click **Endpoints**.
   - You will see two Gateway endpoints (`com.amazonaws.<region>.s3` and `com.amazonaws.<region>.dynamodb`) with status **available**.

---

## 5. Clean Up (Destroy)

When you are ready to move to **Stage 6**:
```bash
terraform destroy
```
Type `yes`.

Proceed to `../stage_06_security_groups`!
