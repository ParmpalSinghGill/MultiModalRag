# Stage 09: Step Functions Orchestration & EventBridge Pipes

This stage is organized into two distinct parts:

```text
stage_09_step_functions/
|-- independent/   # RECOMMENDED: Standalone Step Functions State Machine + EventBridge Pipe + SQS trigger
`-- cumulative/    # INTEGRATED: Full end-to-end ingestion pipeline connected to S3 and Fargate workers
```

---

## 1. Estimated Cost Breakdown

| Component | Billing Model | Hourly Cost (Estimated) |
|---|---|---|
| Step Functions State Machine | Standard (First 4,000 state transitions/mo free) | **$0.00 / hour** when idle ($0.025 per 1,000 transitions) |
| Amazon EventBridge Pipe | Free while idle | **$0.00 / hour** ($0.40 per million requests) |
| SQS Trigger Queue | Free while idle | **$0.00 / hour** |
| CloudWatch Execution Logging | First 5 GB free | **$0.00 / hour** |
| **Total Independent Idle Cost** | | **$0.00 / hour** |

---

## 2. Part 1: Independent Mode (Recommended)
Learn visual workflow orchestration and pipe event routing in **complete isolation**!
Contains zero VPC, zero S3 buckets, zero DynamoDB, zero KMS. Deploys in ~10 seconds!

```bash
cd infra/stages/stage_09_step_functions/independent
terraform init
terraform apply
```

### Live Test:
```bash
QUEUE_URL=$(terraform output -raw trigger_queue_url)
aws sqs send-message --queue-url $QUEUE_URL --message-body '{"doc_id": "test-doc-001"}'
```
- Open AWS Console -> **Step Functions** -> `mfrag-dev-workflow-standalone` to see the live execution triggered by EventBridge Pipe!

### Clean Up:
```bash
terraform destroy
```

---

## 3. Part 2: Cumulative Mode
```bash
cd infra/stages/stage_09_step_functions/cumulative
terraform init
terraform apply
```
