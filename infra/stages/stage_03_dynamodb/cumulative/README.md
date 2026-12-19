# Stage 03: DynamoDB Tables (Fast NoSQL Metadata & Audit Logs)

Welcome to Stage 3! In this stage, we take everything from **Stage 1** (S3 Storage) and **Stage 2** (KMS Encryption) and add **Amazon DynamoDB** NoSQL tables for metadata tracking and platform audit logging.

---

## 1. What You Will Learn

### New Terraform Concepts
- **`resource "aws_dynamodb_table"`**: How to declare serverless NoSQL tables in Terraform.
- **Nested Schema Blocks**: Defining `attribute`, `global_secondary_index`, `server_side_encryption`, and `ttl`.
- **Extending IAM / KMS Policies**: We updated our `data "aws_iam_policy_document" "kms"` statement to include `"dynamodb.amazonaws.com"` so DynamoDB can use our KMS key.

### New AWS Concepts
- **Amazon DynamoDB**: A fully managed, ultra-fast NoSQL database service delivering single-digit millisecond performance at any scale.
- **`billing_mode = "PAY_PER_REQUEST"` (On-Demand)**: You do not need to guess read/write capacity or pay for idle capacity. When you are not inserting or reading items, it costs **$0.00**.
- **Partition Keys & Secondary Indexes**:
  - `doc_id` is the primary partition key for instant lookup (`GET /jobs/{doc_id}`).
  - `global_secondary_index` (`by_status`): Allows the system to query all documents with a given status (e.g. `PENDING`, `PARSING`, `COMPLETED`) sorted by `created_at`.
- **Point-in-Time Recovery (PITR)**: Provides continuous backups of your DynamoDB data, allowing you to restore to any second in the past 35 days.
- **Time to Live (TTL)**: Enables automatic expiration and deletion of expired records (such as audit logs older than 90 days) without consuming write throughput or incurring extra cost.

---

## 2. File Structure

```text
stage_03_dynamodb/
|-- variables.tf  # Input parameters
|-- main.tf       # KMS + S3 + DynamoDB (documents table & control table)
|-- outputs.tf    # S3 Bucket, KMS ARN, DynamoDB Table Names & ARNs
`-- README.md     # This guide
```

---

## 3. How to Deploy & Verify (Step-by-Step)

### Step 1: Initialize
```bash
cd infra/stages/stage_03_dynamodb
terraform init
```

### Step 2: Review the Plan
```bash
terraform plan
```
> Notice: Terraform plans to create 9 resources (5 from S3, 2 from KMS, 2 DynamoDB tables).

### Step 3: Apply
```bash
terraform apply
```
Type `yes` when prompted.

---

## 4. What to Check in the AWS Management Console

1. **Check DynamoDB in AWS Console**:
   - Go to **Amazon DynamoDB** -> **Tables** (in the left sidebar).
   - You will see two tables: `mfrag-dev-documents` and `mfrag-dev-control`.
2. **Inspect the `documents` Table**:
   - Click `mfrag-dev-documents`.
   - **Table overview**: Partition key is `doc_id (String)`.
   - **Indexes tab**: View Global Secondary Index `by_status` (`status` Partition key, `created_at` Sort key).
   - **Backups tab**: *Point-in-time recovery* shows **Enabled**.
   - **Encryption tab**: *KMS key* shows your customer-managed key from Stage 2.
3. **Inspect the `control` Table**:
   - Click `mfrag-dev-control` -> **Additional settings** tab.
   - *Time to Live (TTL)*: Shows **Enabled** with attribute `ttl`.

### Optional CLI Verification:
Insert a dummy record and read it back:
```bash
DOC_TABLE=$(terraform output -raw documents_table_name)
aws dynamodb put-item --table-name $DOC_TABLE --item '{"doc_id": {"S": "doc-001"}, "status": {"S": "PENDING"}, "created_at": {"S": "2026-11-18T10:00:00Z"}}'
aws dynamodb get-item --table-name $DOC_TABLE --key '{"doc_id": {"S": "doc-001"}}'
aws dynamodb delete-item --table-name $DOC_TABLE --key '{"doc_id": {"S": "doc-001"}}'
```

---

## 5. Clean Up (Destroy)

When you are ready to move to **Stage 4**:
```bash
terraform destroy
```
Type `yes` to delete all created resources.

Proceed to `../stage_04_sqs_queues`!
