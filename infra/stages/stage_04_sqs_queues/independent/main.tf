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
      Stage       = "stage-04-sqs-independent"
    }
  }
}

locals {
  prefix = "${var.project}-${var.environment}"
}

# ---------------------------------------------------------------------------
# Independent SQS Queues & Dead-Letter Queue
# Learn SQS and dead-letter routing in complete isolation!
# ---------------------------------------------------------------------------

# Dead Letter Queue: captures failed messages for up to 14 days
resource "aws_sqs_queue" "dlq" {
  name                      = "${local.prefix}-ingest-dlq-standalone"
  message_retention_seconds = 1209600 # 14 days
}

# Main Ingest Queue: long-polling and redrive policy
resource "aws_sqs_queue" "ingest" {
  name                       = "${local.prefix}-ingest-standalone"
  message_retention_seconds  = 1209600
  visibility_timeout_seconds = 300 # 5 minutes
  receive_wait_time_seconds  = 20  # Long polling

  # Automatically move poison messages to the DLQ after 5 attempts
  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.dlq.arn
    maxReceiveCount     = 5
  })
}
