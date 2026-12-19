# Stage 09 (Independent): Pure Step Functions & EventBridge Pipe

This is the **independent, standalone** version of Stage 09. It deploys **ONLY** the AWS Step Functions State Machine, an EventBridge Pipe, and a dedicated test SQS queue.
It contains **zero VPC resources, zero S3 buckets, zero DynamoDB tables, and zero KMS keys**, deploying in ~10 seconds!

## Quick Run
```bash
cd infra/stages/stage_09_step_functions/independent
terraform init
terraform apply
```

## Live Test (Send message to SQS -> Watch Step Functions fire!)
```bash
QUEUE_URL=$(terraform output -raw trigger_queue_url)

# Send a test event to the queue
aws sqs send-message --queue-url $QUEUE_URL --message-body '{"doc_id": "test-doc-001"}'
```
- Open AWS Console -> **Step Functions** -> click `mfrag-dev-workflow-standalone` -> view the live execution triggered by EventBridge Pipe!

## Clean Up
```bash
terraform destroy
```
