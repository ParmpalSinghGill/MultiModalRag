# Stage 02: KMS Encryption (Customer Managed Encryption Keys)

Welcome to Stage 2! In this stage, we take everything from **Stage 1** (S3 Bucket, Versioning, Security Policy) and add **AWS Key Management Service (KMS)** to control encryption at rest with our own Customer Managed Key (CMK).

---

## 1. What You Will Learn

### New Terraform Concepts
- **`data "aws_iam_policy_document"`**: A clean, type-safe Terraform block for writing JSON IAM and resource policies without messy string escaping.
- **Resource Inter-dependencies**: How `aws_s3_bucket_server_side_encryption_configuration` references `aws_kms_key.main.arn`. Terraform automatically computes the dependency graph and creates the KMS key *before* applying it to S3!
- **`data "aws_partition"`**: Detects whether you are running in standard AWS (`aws`), AWS GovCloud (`aws-us-gov`), or AWS China (`aws-cn`).

### New AWS Concepts
- **AWS KMS (Key Management Service)**: Gives you centralized control over encryption keys used to protect your data across AWS services.
- **Customer Managed Key (CMK) vs AWS Managed Key**:
  - AWS-managed keys (`aws/s3`) cannot be shared across services or custom roles easily, and you cannot customize their rotation or policy.
  - Customer Managed Keys give you full control over who can encrypt/decrypt, audit logs via CloudTrail, and automatic yearly key rotation.
- **KMS Key Policy**: Every KMS key must have a resource policy. If the root account is not granted `kms:*`, the key can become permanently unmanageable (orphaned).
- **S3 Bucket Keys (`bucket_key_enabled = true`)**: S3 caches data keys for objects in the bucket, reducing calls to KMS and cutting KMS billing costs by up to 99%.

---

## 2. File Structure

```text
stage_02_kms_encryption/
|-- variables.tf  # Input parameters
|-- main.tf       # KMS Key, Key Policy, Alias + S3 Bucket with KMS Encryption
|-- outputs.tf    # S3 Bucket Name + KMS ARN & Alias
`-- README.md     # This guide
```

---

## 3. How to Deploy & Verify (Step-by-Step)

### Step 1: Initialize
```bash
cd infra/stages/stage_02_kms_encryption
terraform init
```

### Step 2: Review the Plan
```bash
terraform plan
```
> Notice: Terraform plans to create 7 resources (the 5 from Stage 1 + the KMS Key and KMS Alias).

### Step 3: Apply
```bash
terraform apply
```
Type `yes` when prompted.

---

## 4. What to Check in the AWS Management Console

1. **Check the KMS Key**:
   - In the AWS Console, search for **KMS** (Key Management Service).
   - In the left sidebar, click **Customer managed keys**.
   - You will see `alias/mfrag-dev`.
   - Click it to view:
     - **Key Policy**: Shows your root account and S3 service access.
     - **Key rotation**: Shows **Automatically rotate this KMS key every year** is **Enabled**.
2. **Check the S3 Bucket**:
   - Go to **S3** -> click your `mfrag-dev-documents-...` bucket -> **Properties**.
   - Under **Default encryption**, you will now see:
     - *Encryption type*: **Server-side encryption with AWS Key Management Service keys (SSE-KMS)**.
     - *AWS KMS key*: Matches your `alias/mfrag-dev` ARN!
     - *Bucket Key*: **Enabled**.

---

## 5. Clean Up (Destroy)

When you are ready to move to **Stage 3**:
```bash
terraform destroy
```
Type `yes`. Note: AWS KMS keys have a safety deletion window (default 7 days) to prevent permanent accidental data loss.

Proceed to `../stage_03_dynamodb`!
