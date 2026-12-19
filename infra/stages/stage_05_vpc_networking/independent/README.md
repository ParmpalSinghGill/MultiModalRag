# Stage 05 (Independent): Pure VPC Networking

This is the **independent, standalone** version of Stage 05. It deploys **ONLY** the Amazon VPC, Subnets, Route Tables, Internet Gateway, and free S3/DynamoDB Gateway Endpoints.
It contains **zero S3 buckets, zero DynamoDB tables, zero KMS keys, and zero SQS queues**, so it deploys in ~10 seconds!

## Quick Run
```bash
cd infra/stages/stage_05_vpc_networking/independent
terraform init
terraform apply
```

## Verify in AWS Console
- Go to AWS Console -> **VPC** -> **Your VPCs**.
- Click the VPC named `mfrag-dev-standalone` -> click the **Resource map** tab: view the interactive visual map of Subnets, Route Tables, and Gateway connections!

## Clean Up
```bash
terraform destroy
```
