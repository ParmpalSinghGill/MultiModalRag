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
      Stage       = "stage-02-kms-independent"
    }
  }
}

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

locals {
  prefix     = "${var.project}-${var.environment}"
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
}

# ---------------------------------------------------------------------------
# Independent KMS Customer Managed Key (CMK)
# Learn KMS in complete isolation without creating any other AWS resources!
# ---------------------------------------------------------------------------

# Key Policy: Defines root account admin and service access
data "aws_iam_policy_document" "kms" {
  statement {
    sid       = "EnableRootAccountManagement"
    effect    = "Allow"
    actions   = ["kms:*"]
    resources = ["*"]
    principals {
      type        = "AWS"
      identifiers = ["arn:${local.partition}:iam::${local.account_id}:root"]
    }
  }

  statement {
    sid    = "AllowAWSServicesAccess"
    effect = "Allow"
    actions = [
      "kms:Decrypt",
      "kms:GenerateDataKey*",
      "kms:DescribeKey"
    ]
    resources = ["*"]
    principals {
      type = "Service"
      identifiers = [
        "s3.amazonaws.com",
        "dynamodb.amazonaws.com",
        "sqs.amazonaws.com"
      ]
    }
  }
}

# The Customer-Managed Key
resource "aws_kms_key" "main" {
  description             = "${local.prefix} master encryption key (standalone learning)"
  deletion_window_in_days = 7
  enable_key_rotation     = true
  policy                  = data.aws_iam_policy_document.kms.json
}

# Friendly alias for the KMS key (e.g. alias/mfrag-dev-standalone)
resource "aws_kms_alias" "main" {
  name          = "alias/${local.prefix}-standalone"
  target_key_id = aws_kms_key.main.key_id
}
