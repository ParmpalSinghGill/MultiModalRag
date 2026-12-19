# Stage 04: SQS Queues & S3 Event Routing (Decoupled Ingestion)

Welcome to Stage 4! In this stage, we take everything from **Stage 1** (S3 Storage), **Stage 2** (KMS Encryption), and **Stage 3** (DynamoDB NoSQL) and add **Amazon SQS (Simple Queue Service)** with a Dead-Letter Queue (DLQ). We also wire S3 to **automatically push an event message into SQS** whenever a file is uploaded!

---

## 1. What You Will Learn

### New Terraform Concepts
- **`resource "aws_sqs_queue"`**: Declaring message queues with dead-letter queue routing (`redrive_policy`).
- **`resource "aws_sqs_queue_policy"`**: Authorizing an external AWS service (S3) to publish messages (`sqs:SendMessage`) into your queue.
- **`resource "aws_s3_bucket_notification"`**: Using dynamic blocks (`dynamic "queue"`) to iterate over list variables (`document_suffixes`) and configure S3 upload triggers without repeating code.
- **`depends_on`**: Ensuring the queue policy exists before telling S3 to publish to it.

### New AWS Concepts
- **Amazon SQS (Simple Queue Service)**: Fully managed message queuing service for decoupling application components and asynchronous background processing.
- **Dead-Letter Queue (DLQ)**: A dedicated queue where poison/failing messages are isolated after multiple retries (`maxReceiveCount = 5`) so they don't block healthy documents.
- **Visibility Timeout (`visibility_timeout_seconds = 300`)**: The duration that a worker has to process a document before the message becomes visible to other workers again.
- **Long Polling (`receive_wait_time_seconds = 20`)**: Workers wait up to 20 seconds for a message to arrive instead of constantly polling empty queues, drastically reducing AWS billable API requests.
- **S3 Bucket Notifications**: Native AWS integration that sends an event payload to SQS whenever a `.pdf`, `.docx`, `.png`, etc. is created under the `raw/` folder in your bucket.

---

## 2. File Structure

```text
stage_04_sqs_queues/
|-- variables.tf  # Input parameters (project, environment, document_suffixes)
|-- main.tf       # KMS + S3 + DynamoDB + SQS (Main + DLQ) + S3 Event Notifications
|-- outputs.tf    # S3, KMS, DynamoDB, SQS Queue URLs & ARNs
`-- README.md     # This guide
```

---

## 3. How to Deploy & Verify (Step-by-Step)

### Step 1: Initialize
```bash
cd infra/stages/stage_04_sqs_queues
terraform init
```

### Step 2: Review the Plan
```bash
terraform plan
```
> Notice: Terraform plans to add the SQS queues, queue policy, and S3 bucket notifications.

### Step 3: Apply
```bash
terraform apply
```
Type `yes` when prompted.

---

## 4. What to Check in the AWS Management Console & Live Test

### 1. View SQS in AWS Console
- Go to **Amazon SQS** -> **Queues**.
- You will see two queues:
  - `mfrag-dev-ingest`
  - `mfrag-dev-ingest-dlq`
- Click `mfrag-dev-ingest` -> **Dead-letter queue tab**: View that it points to `mfrag-dev-ingest-dlq` with a Maximum receives of 5.

### 2. Live End-to-End Test (Upload a file -> See it in SQS!)
Let's test the real cloud event wire:
```bash
BUCKET_NAME=$(terraform output -raw bucket_name)
QUEUE_URL=$(terraform output -raw ingest_queue_url)

# 1. Upload a dummy PDF to the raw/ folder
echo "Sample PDF content" > sample.pdf
aws s3 cp sample.pdf s3://$BUCKET_NAME/raw/sample.pdf

# 2. Check SQS queue: The S3 event notification immediately landed in the queue!
aws sqs receive-message --queue-url $QUEUE_URL

# 3. Clean up the test file
rm sample.pdf
aws s3 rm s3://$BUCKET_NAME/raw/sample.pdf
```
> You will see the JSON event payload returned by SQS describing the newly uploaded file!

---

## 5. Clean Up (Destroy)

When you are ready to move to **Stage 5**:
```bash
terraform destroy
```
Type `yes`.

Proceed to `../stage_05_vpc_networking`!
