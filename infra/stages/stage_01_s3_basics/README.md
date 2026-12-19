# Stage 01: S3 Basics (Your First Terraform & AWS Step)

Welcome to Stage 1! In this stage, you will learn the foundational building blocks of Terraform while provisioning an industry-standard, secure AWS S3 bucket.

---

## 1. Estimated Cost Breakdown

| Component | Billing Model | Hourly Cost (Estimated) |
|---|---|---|
| S3 Bucket Creation & Management | Always Free | **$0.00 / hour** |
| S3 Storage | Standard ($0.025 / GB / month) | **$0.00 / hour** (Testing with sample files is under $0.0001) |
| Data Transfer In | Free | **$0.00 / hour** |
| **Total Idle Cost** | | **$0.00 / hour** |

> [!TIP]
> You can leave this bucket running or test uploads freely without incurring billable hourly charges.

---

## 2. What You Will Learn

### Terraform Concepts
- **`terraform` Block**: Defines required Terraform version and provider plugins (`hashicorp/aws`).
- **`provider "aws"` Block**: Configures target region (`ap-southeast-2`) and **default tags** applied automatically.
- **`variable` Block**: Declares reconfigurable inputs with types and defaults.
- **`data` Block**: Queries AWS for existing information (fetching AWS Account ID via `data "aws_caller_identity"`).
- **`locals` Block**: Computes intermediate values to keep your code clean and DRY.
- **`resource` Block**: Declares cloud infrastructure to create and manage.
- **`output` Block**: Prints useful values to the console after deployment.

### AWS Concepts
- **Amazon S3**: Object storage holding raw documents, processed chunks, and figures.
- **S3 Versioning**: Keeps multiple variants of an object in the same bucket.
- **Server-Side Encryption (AES256)**: Automatically encrypts data at rest.
- **Block Public Access (BPA)**: Ensures no public internet access.
- **Bucket Policy (TLS Enforced)**: Denies all HTTP requests not sent over HTTPS.

---

## 3. How to Deploy & Verify (Step-by-Step)

```bash
cd infra/stages/stage_01_s3_basics/independent
terraform init
terraform plan
terraform apply
```

### CLI Verification:
```bash
BUCKET_NAME=$(terraform output -raw bucket_name)
echo "Hello MultiFormat RAG" > test.txt
aws s3 cp test.txt s3://$BUCKET_NAME/test.txt
aws s3 ls s3://$BUCKET_NAME/
rm test.txt
```

---

## 4. Clean Up (Destroy)
```bash
terraform destroy
```
Proceed to `../stage_02_kms_encryption`!
