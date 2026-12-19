terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.region
  default_tags {
    tags = {
      Project     = var.project
      Environment = var.environment
      ManagedBy   = "terraform"
      Stage       = "stage-09-sfn-independent"
    }
  }
}

data "aws_partition" "current" {}

locals {
  prefix    = "${var.project}-${var.environment}"
  partition = data.aws_partition.current.partition
}

# ---------------------------------------------------------------------------
# Independent Step Functions State Machine & EventBridge Pipe
# Learn visual workflow orchestration and pipe event routing in isolation!
# ZERO VPC, ZERO S3, ZERO DynamoDB, ZERO KMS!
# ---------------------------------------------------------------------------

# 1. Standalone SQS Queue to trigger the pipe
resource "aws_sqs_queue" "pipe_trigger" {
  name = "${local.prefix}-trigger-standalone"
}

# 2. Step Functions IAM Role
data "aws_iam_policy_document" "sfn_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["states.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "state_machine" {
  name               = "${local.prefix}-sfn-s9-standalone"
  assume_role_policy = data.aws_iam_policy_document.sfn_assume.json
}

data "aws_iam_policy_document" "sfn_policy" {
  statement {
    sid = "CloudWatchLogsDelivery"
    actions = [
      "logs:CreateLogDelivery",
      "logs:GetLogDelivery",
      "logs:UpdateLogDelivery",
      "logs:DeleteLogDelivery",
      "logs:ListLogDeliveries",
      "logs:PutResourcePolicy",
      "logs:DescribeResourcePolicies",
      "logs:DescribeLogGroups"
    ]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "state_machine" {
  name   = "sfn-cloudwatch-logging"
  role   = aws_iam_role.state_machine.id
  policy = data.aws_iam_policy_document.sfn_policy.json
}

# 3. CloudWatch Log Group for State Machine
resource "aws_cloudwatch_log_group" "state_machine" {
  name              = "/aws/vendedlogs/states/${local.prefix}-s9-standalone"
  retention_in_days = 30
}

# 4. AWS Step Functions State Machine (Sequential Workflow Demonstration)
resource "aws_sfn_state_machine" "ingest" {
  name     = "${local.prefix}-workflow-standalone"
  type     = "STANDARD"
  role_arn = aws_iam_role.state_machine.arn

  definition = jsonencode({
    Comment = "Standalone MultiFormat RAG Ingestion Workflow Demonstration"
    StartAt = "ParseStep"
    States = {
      ParseStep = {
        Type   = "Pass"
        Result = { status = "DocumentParsed", extractedChunks = 12 }
        Next   = "IndexStep"
      }
      IndexStep = {
        Type   = "Pass"
        Result = { status = "ChunksIndexed", vectorDimension = 1024 }
        End    = true
      }
    }
  })

  logging_configuration {
    include_execution_data = true
    level                  = "ALL"
    log_destination        = "${aws_cloudwatch_log_group.state_machine.arn}:*"
  }

  depends_on = [aws_iam_role_policy.state_machine]
}

# 5. EventBridge Pipe IAM Role
data "aws_iam_policy_document" "pipe_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["pipes.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "pipe" {
  name               = "${local.prefix}-pipe-s9-standalone"
  assume_role_policy = data.aws_iam_policy_document.pipe_assume.json
}

data "aws_iam_policy_document" "pipe_policy" {
  statement {
    sid       = "ReadSqs"
    actions   = ["sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes"]
    resources = [aws_sqs_queue.pipe_trigger.arn]
  }
  statement {
    sid       = "StartStateMachine"
    actions   = ["states:StartExecution"]
    resources = [aws_sfn_state_machine.ingest.arn]
  }
}

resource "aws_iam_role_policy" "pipe" {
  name   = "pipe-execution"
  role   = aws_iam_role.pipe.id
  policy = data.aws_iam_policy_document.pipe_policy.json
}

# 6. Amazon EventBridge Pipe (Connects SQS Queue directly to Step Functions)
resource "aws_pipes_pipe" "ingest" {
  name          = "${local.prefix}-pipe-standalone"
  role_arn      = aws_iam_role.pipe.arn
  source        = aws_sqs_queue.pipe_trigger.arn
  target        = aws_sfn_state_machine.ingest.arn
  desired_state = "RUNNING"

  source_parameters {
    sqs_queue_parameters {
      batch_size = 1
    }
  }

  target_parameters {
    step_function_state_machine_parameters {
      invocation_type = "FIRE_AND_FORGET"
    }
  }
}
