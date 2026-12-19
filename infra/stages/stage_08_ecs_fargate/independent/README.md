# Stage 08 (Independent): Pure ECS Fargate Cluster & Task Definitions

This is the **independent, standalone** version of Stage 08. It deploys **ONLY** the Amazon ECS Fargate cluster, CloudWatch log group, and the two Fargate Task Definitions (`parse` and `index`).
It contains **zero VPC resources, zero S3 buckets, zero DynamoDB tables, and zero KMS keys**, deploying in ~10 seconds!

## Quick Run
```bash
cd infra/stages/stage_08_ecs_fargate/independent
terraform init
terraform apply
```

## Verify in AWS Console
- Go to AWS Console -> **ECS** -> **Clusters** -> view cluster `mfrag-dev-standalone`.
- Go to **Task definitions** -> inspect `mfrag-dev-parse-standalone` and see the 4 vCPU, 16 GB RAM, and 50 GB storage allocations.

## Clean Up
```bash
terraform destroy
```
