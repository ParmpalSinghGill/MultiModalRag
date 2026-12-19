# Stage 01: S3 Basics (Your First Terraform & AWS Step)

Welcome to Stage 1! In this stage, you will learn the foundational building blocks of Terraform while provisioning an industry-standard, secure AWS S3 bucket.

---

## 1. What You Will Learn

### Terraform Concepts
- **`terraform` Block**: Defines the required Terraform version and required provider plugins (`hashicorp/aws`).
- **`provider "aws"` Block**: Configures your target cloud provider, AWS region, and **default tags** applied to every resource automatically.
- **`variable` Block**: Declares reconfigurable inputs with types and default values.
- **`data` Block**: Queries AWS for existing information (here: fetching your AWS Account ID via `data "aws_caller_identity"`).
- **`locals` Block**: Computes intermediate values (e.g. string concatenation) to keep your code clean and DRY.
- **`resource` Block**: Declares cloud infrastructure to create and manage.
- **`output` Block**: Prints useful values to the console after deployment.

### AWS Concepts
- **Amazon S3 (Simple Storage Service)**: Object storage service used to hold raw documents, processed chunks, and figures in the RAG pipeline.
- **S3 Bucket Naming**: S3 bucket names must be **globally unique across all AWS accounts in the world**. We ensure uniqueness by appending your AWS Account ID: `mfrag-dev-documents-<account_id>`.
- **S3 Versioning**: Keeps multiple variants of an object in the same bucket. Protects against accidental overwrites or deletes.
- **Server-Side Encryption (SSE)**: Automatically encrypts data at rest using AES256 before saving to disk.
- **Block Public Access (BPA)**: An essential AWS security control that prevents anyone on the public internet from reading or writing to your bucket.
- **Bucket Policy (TLS Enforced)**: Denies all HTTP requests that are not sent over encrypted HTTPS.

---

## 2. File Structure

```text
stage_01_s3_basics/
|-- variables.tf  # Input parameters (project, environment, region)
|-- main.tf       # AWS Provider + S3 Bucket, Versioning, Encryption, Security Policy
|-- outputs.tf    # Outputs (bucket name, ARN, region)
`-- README.md     # This guide
```

---

## 3. How to Deploy & Verify (Step-by-Step)

### Prerequisites
Make sure your AWS CLI is configured with credentials:
```bash
aws sts get-caller-identity
```

### Step 1: Initialize Terraform
Navigate to this directory and initialize Terraform. This downloads the AWS provider plugin into a hidden `.terraform/` directory:
```bash
cd infra/stages/stage_01_s3_basics
terraform init
```

### Step 2: Review the Execution Plan
Run `plan` to see exactly what Terraform will create **before** touching AWS:
```bash
terraform plan
```
> Notice: Terraform will report `Plan: 5 to add, 0 to change, 0 to destroy.`

### Step 3: Apply & Deploy
Deploy the resources to AWS:
```bash
terraform apply
```
Type `yes` when prompted. Within seconds, your S3 bucket is live!

---

## 4. What to Check in the AWS Management Console

1. Open the **AWS Console** and search for **S3** (or navigate to `https://s3.console.aws.amazon.com/s3/home`).
2. Find the bucket named `mfrag-dev-documents-<your-account-id>` and click into it.
3. Check the tabs:
   - **Properties**:
     - *Bucket Versioning*: Shows **Enabled**.
     - *Default encryption*: Shows **Server-side encryption with Amazon S3 managed keys (SSE-S3) / AES256**.
   - **Permissions**:
     - *Block public access (bucket settings)*: All 4 settings show **On (Blocked)**.
     - *Bucket policy*: View the policy requiring `aws:SecureTransport = false` -> `Deny`.

### Optional CLI Verification:
Upload a quick test text file and see it stored safely:
```bash
BUCKET_NAME=$(terraform output -raw bucket_name)
echo "Hello MultiFormat RAG" > test.txt
aws s3 cp test.txt s3://$BUCKET_NAME/test.txt
aws s3 ls s3://$BUCKET_NAME/
rm test.txt
aws s3 rm s3://$BUCKET_NAME/test.txt
```

---

## 5. Clean Up (Destroy)

When you are satisfied and ready to move to **Stage 2**:
```bash
terraform destroy
```
Type `yes` to cleanly delete the S3 bucket.

Proceed to `../stage_02_kms_encryption`!
