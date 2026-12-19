# Stage 04: SQS Queues (Decoupled Messaging)

This stage is organized into two distinct parts:

```text
stage_04_sqs_queues/
|-- independent/   # RECOMMENDED: Pure SQS Ingest Queue + Dead-Letter Queue (DLQ)
`-- cumulative/    # INTEGRATED: Combined with S3, KMS, DynamoDB, and automated S3 event notifications
```

---

## 1. Estimated Cost Breakdown

| Component | Billing Model | Hourly Cost (Estimated) |
|---|---|---|
| SQS Queue & DLQ Existence | Always Free | **$0.00 / hour** |
| Standard Queue Requests | First 1,000,000 requests/mo free | **$0.00** during testing |
| Long Polling (`receive_wait_time = 20`) | Reduces billable calls by 90%+ | **$0.00 / hour** |
| **Total Independent Idle Cost** | | **$0.00 / hour** |

---

## 2. Part 1: Independent Mode (Recommended)
Learn Amazon SQS, dead-letter routing, and long polling in **complete isolation** without creating S3 buckets or DynamoDB tables. Deploys in ~3 seconds!

```bash
cd infra/stages/stage_04_sqs_queues/independent
terraform init
terraform apply
```

### What It Deploys:
- `aws_sqs_queue.ingest`: 5-minute visibility timeout, 20-second long polling
- `aws_sqs_queue.dlq`: 14-day message retention
- Redrive policy automatically routing failed messages to the DLQ after 5 attempts

### CLI Test:
```bash
QUEUE_URL=$(terraform output -raw ingest_queue_url)
aws sqs send-message --queue-url $QUEUE_URL --message-body '{"event": "test_document_uploaded"}'
aws sqs receive-message --queue-url $QUEUE_URL
```

### Clean Up:
```bash
terraform destroy
```

---

## 3. Part 2: Cumulative Mode
Combines SQS with S3 bucket notifications, KMS encryption, and DynamoDB.

```bash
cd infra/stages/stage_04_sqs_queues/cumulative
terraform init
terraform apply
```
