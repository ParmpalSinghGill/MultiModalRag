# Stage 06 (Independent): Pure Security Groups & Micro-Segmentation

This is the **independent, standalone** version of Stage 06. It deploys a minimal VPC and the **7 zero-trust security groups** with their inter-service flow rules.
It contains **zero S3 buckets, zero DynamoDB tables, zero KMS keys, and zero SQS queues**, allowing you to inspect the network security architecture cleanly in seconds!

## Quick Run
```bash
cd infra/stages/stage_06_security_groups/independent
terraform init
terraform apply
```

## Verify in AWS Console
- Go to AWS Console -> **EC2** -> **Security Groups**.
- Filter by `mfrag-dev`: inspect `mfrag-dev-opensearch-standalone` and see that inbound access is strictly restricted to the `api` and `worker` security groups!

## Clean Up
```bash
terraform destroy
```
