# Stage 04 (Independent): Pure Amazon SQS Queues & DLQ

This is the **independent, standalone** version of Stage 04. It deploys **ONLY** the SQS Queue and Dead-Letter Queue (DLQ), with zero external dependencies (no S3 bucket or DynamoDB).

## Quick Run
```bash
cd infra/stages/stage_04_sqs_queues/independent
terraform init
terraform apply
```

## Verify & Test via AWS CLI
```bash
QUEUE_URL=$(terraform output -raw ingest_queue_url)

# 1. Send a test message
aws sqs send-message --queue-url $QUEUE_URL --message-body '{"event": "test_document_uploaded"}'

# 2. Receive and inspect the message
aws sqs receive-message --queue-url $QUEUE_URL
```

## Clean Up
```bash
terraform destroy
```
