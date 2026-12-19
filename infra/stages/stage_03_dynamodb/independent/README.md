# Stage 03 (Independent): Pure Amazon DynamoDB Tables

This is the **independent, standalone** version of Stage 03. It deploys **ONLY** the DynamoDB NoSQL tables (`documents` and `control`), using default AWS encryption so it requires zero S3 or custom KMS setup.

## Quick Run
```bash
cd infra/stages/stage_03_dynamodb/independent
terraform init
terraform apply
```

## Verify & Test via AWS CLI
```bash
TABLE=$(terraform output -raw documents_table_name)
aws dynamodb put-item --table-name $TABLE --item '{"pk": {"S": "doc-001"}, "sk": {"S": "meta"}, "status": {"S": "READY"}}'
aws dynamodb get-item --table-name $TABLE --key '{"pk": {"S": "doc-001"}, "sk": {"S": "meta"}}'
```

## Clean Up
```bash
terraform destroy
```
