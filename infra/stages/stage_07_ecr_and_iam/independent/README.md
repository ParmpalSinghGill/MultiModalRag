# Stage 07 (Independent): Pure ECR & IAM Roles

This is the **independent, standalone** version of Stage 07. It deploys **ONLY** the Amazon ECR container registries and the ECS Task/Execution IAM roles.
It contains **zero VPC resources, zero S3 buckets, zero DynamoDB tables, and zero KMS keys**, deploying in ~5 seconds!

## Quick Run
```bash
cd infra/stages/stage_07_ecr_and_iam/independent
terraform init
terraform apply
```

## Verify in AWS Console
- Go to AWS Console -> **ECR** -> view repositories `mfrag-dev/api-standalone` and `mfrag-dev/worker-standalone`.
- Go to AWS Console -> **IAM** -> **Roles** -> view `mfrag-dev-ecs-execution-standalone`.

## Clean Up
```bash
terraform destroy
```
