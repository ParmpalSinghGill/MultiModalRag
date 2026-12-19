# Stage 02: KMS Encryption (Customer Managed Encryption Keys)

This stage is organized into two distinct parts:

```text
stage_02_kms_encryption/
|-- independent/   # RECOMMENDED: Pure Customer Managed Key (CMK) + Alias + Key Policy
`-- cumulative/    # INTEGRATED: KMS Key + S3 Bucket using SSE-KMS encryption
```

---

## 1. Estimated Cost Breakdown

| Component | Billing Model | Hourly Cost (Estimated) | Monthly Cost |
|---|---|---|---|
| AWS KMS Customer Managed Key | Flat fee per key | **~$0.0014 / hour** | **$1.00 / key / month** |
| KMS Requests (First 20,000 free) | Pay per 10,000 requests | **$0.00** during testing | $0.03 / 10k requests |
| KMS Key Alias | Always Free | **$0.00 / hour** | $0.00 |
| **Total Hourly Cost** | | **~$0.0014 / hour** (~0.14 cents/hr) | **~$1.00 / month** |

> [!NOTE]
> KMS keys are billed at \$1.00/month prorated hourly. If you deploy this stage for 2 hours of testing and destroy it, the cost is less than **$0.003 (less than a third of a cent)**!

---

## 2. Part 1: Independent Mode (Recommended)
Learn AWS KMS in **complete isolation** without creating or waiting for S3 buckets. Deploys in ~2 seconds!

```bash
cd infra/stages/stage_02_kms_encryption/independent
terraform init
terraform apply
```

### What It Deploys:
- `aws_kms_key.main`: Customer Managed Key with automated yearly key rotation and 7-day deletion window
- `aws_kms_alias.main`: Friendly alias (`alias/mfrag-dev-standalone`)
- `data.aws_iam_policy_document.kms`: Root account administration and AWS service permissions

### Clean Up:
```bash
terraform destroy
```

---

## 3. Part 2: Cumulative Mode
Combines the KMS key with the S3 bucket from Stage 1 using `SSE-KMS` and `bucket_key_enabled = true` (which cuts KMS API calls by 99%).

```bash
cd infra/stages/stage_02_kms_encryption/cumulative
terraform init
terraform apply
```
