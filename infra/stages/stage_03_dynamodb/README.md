# Stage 03: DynamoDB Tables (Fast NoSQL Metadata & Audit Logs)

This stage is organized into two distinct parts:

```text
stage_03_dynamodb/
|-- independent/   # RECOMMENDED: Pure DynamoDB tables (documents & control)
`-- cumulative/    # INTEGRATED: Combined with S3 and KMS
```

---

## 1. Estimated Cost Breakdown

| Component | Billing Model | Hourly Cost (Estimated) |
|---|---|---|
| DynamoDB Table Existence | `PAY_PER_REQUEST` (On-Demand) | **$0.00 / hour** (Idle cost is zero) |
| DynamoDB Writes | $1.25 per million write units | **$0.00** during testing |
| DynamoDB Reads | $0.25 per million read units | **$0.00** during testing |
| Storage (Free Tier) | First 25 GB free tier | **$0.00 / hour** |
| Point-in-Time Recovery (PITR) | $0.20 per GB / month | **$0.00** during testing |
| Time to Live (TTL) | Always Free | **$0.00 / hour** |
| **Total Independent Idle Cost** | | **$0.00 / hour** |

> [!TIP]
> Because `PAY_PER_REQUEST` billing is configured, DynamoDB charges **$0.00** when you are not running active queries.

---

## 2. Part 1: Independent Mode (Recommended)
Learn Amazon DynamoDB in **complete isolation** using default AWS managed encryption (zero KMS or S3 dependencies). Deploys in ~5 seconds!

```bash
cd infra/stages/stage_03_dynamodb/independent
terraform init
terraform apply
```

### What It Deploys:
- `aws_dynamodb_table.documents`: `pk` and `sk` primary keys, on-demand capacity, PITR enabled
- `aws_dynamodb_table.control`: Platform audit table with automated TTL expiration (`ttl` attribute)

### CLI Test:
```bash
TABLE=$(terraform output -raw documents_table_name)
aws dynamodb put-item --table-name $TABLE --item '{"pk": {"S": "doc-001"}, "sk": {"S": "meta"}, "status": {"S": "READY"}}'
aws dynamodb get-item --table-name $TABLE --key '{"pk": {"S": "doc-001"}, "sk": {"S": "meta"}}'
```

### Clean Up:
```bash
terraform destroy
```

---

## 3. Part 2: Cumulative Mode
Combines DynamoDB with S3 and customer-managed KMS encryption.

```bash
cd infra/stages/stage_03_dynamodb/cumulative
terraform init
terraform apply
```
