# Stage 02 (Independent): Pure AWS KMS Customer Managed Key

This is the **independent, standalone** version of Stage 02. It deploys **ONLY** the AWS KMS Key and Alias, with zero external dependencies (no S3 bucket).

## Quick Run
```bash
cd infra/stages/stage_02_kms_encryption/independent
terraform init
terraform apply
```

## Verify in AWS
- Go to AWS Console -> **KMS (Key Management Service)** -> **Customer managed keys**.
- View `alias/mfrag-dev-standalone` and inspect the Key Policy and automatic key rotation.

## Clean Up
```bash
terraform destroy
```
