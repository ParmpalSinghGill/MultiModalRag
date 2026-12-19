# Stage 09: Step Functions Orchestration & EventBridge Pipes (The Autonomous Pipeline)

Welcome to Stage 9! In this stage, we connect the entire automated processing chain:
**S3 File Upload -> SQS Queue -> EventBridge Pipe -> Step Functions Workflow -> ECS Fargate Tasks (Parse -> Index)**!

---

## 1. What You Will Learn

### New Terraform Concepts
- **`resource "aws_sfn_state_machine"`**: Declaring AWS Step Functions workflows in HCL using JSON ASL (Amazon States Language).
- **`resource "aws_pipes_pipe"`**: Creating point-to-point event integrations between an SQS source and Step Functions target with zero boilerplate code.
- **Service-to-Service IAM Permissions**: Granting Step Functions permission to run ECS tasks (`ecs:RunTask`), pass IAM execution roles (`iam:PassRole`), and handle CloudWatch events.

### New AWS Concepts
- **AWS Step Functions**: Serverless visual workflow orchestrator. It manages task execution order, state passing, retries, and error handling.
- **Synchronous Task Execution (`arn:aws:states:::ecs:runTask.sync`)**: Step Functions launches the Fargate container task, pauses, waits for the container process to exit, verifies exit code `0`, and only then proceeds to the next state.
- **Amazon EventBridge Pipes**: A serverless point-to-point integration engine. It automatically polls the SQS queue, batches messages (`batch_size = 1`), and triggers the Step Functions state machine with the event payload.

---

## 2. File Structure

```text
stage_09_step_functions/
|-- variables.tf  # Input parameters
|-- main.tf       # Stages 1-8 + Step Functions State Machine + EventBridge Pipe + IAM
|-- outputs.tf    # State Machine ARN, Pipe Name & ARN, ECS Cluster
`-- README.md     # This guide
```

---

## 3. How to Deploy & Verify (Step-by-Step)

### Step 1: Initialize
```bash
cd infra/stages/stage_09_step_functions
terraform init
```

### Step 2: Review the Plan
```bash
terraform plan
```
> Notice: Terraform plans to add the Step Functions State Machine, EventBridge Pipe, and their associated IAM roles.

### Step 3: Apply
```bash
terraform apply
```
Type `yes` when prompted.

---

## 4. What to Check in the AWS Management Console

1. **Check Step Functions in AWS Console**:
   - In AWS Console, search for **Step Functions** -> click **State machines**.
   - Click `mfrag-dev-ingestion`.
   - Scroll down to the **Graph view**: AWS draws a visual flowchart showing the sequential execution flow (`StartAt` -> `ParseDocument` -> `IndexChunks` -> `End`).
2. **Check EventBridge Pipes**:
   - Search for **Amazon EventBridge** -> in the left sidebar under *Pipes*, click **Pipes**.
   - Click `mfrag-dev-ingest`:
     - **Source**: Points to your SQS queue `mfrag-dev-ingest`.
     - **Target**: Points to your Step Functions state machine `mfrag-dev-ingestion`.
     - **State**: Shows **RUNNING**.

---

## 5. Clean Up (Destroy)

When you are ready to move to **Stage 10 (The Full Multi-Stack Architecture)**:
```bash
terraform destroy
```
Type `yes`.

Proceed to `../stage_10_full_rag_architecture`!
