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
      Stage       = "stage-03-dynamodb-independent"
    }
  }
}

locals {
  prefix = "${var.project}-${var.environment}"
}

# ---------------------------------------------------------------------------
# Independent DynamoDB Serverless Tables
# Learn DynamoDB in complete isolation without needing S3 or custom KMS keys!
# ---------------------------------------------------------------------------

# Table 1: Ingestion metadata and document status tracking
resource "aws_dynamodb_table" "documents" {
  name         = "${local.prefix}-documents-standalone"
  billing_mode = "PAY_PER_REQUEST" # Serverless on-demand, $0 when not queried
  hash_key     = "pk"
  range_key    = "sk"

  attribute {
    name = "pk"
    type = "S"
  }

  attribute {
    name = "sk"
    type = "S"
  }

  # Time-to-Live (TTL): Records can automatically expire after a set time
  ttl {
    attribute_name = "expires_at"
    enabled        = true
  }

  # AWS-managed server-side encryption (zero KMS cost or setup needed)
  server_side_encryption {
    enabled = true
  }

  # Continuous backup with 35-day restore capability
  point_in_time_recovery {
    enabled = true
  }
}

# Table 2: Audit log for platform actions
resource "aws_dynamodb_table" "control" {
  name         = "${local.prefix}-control-standalone"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "pk"
  range_key    = "sk"

  attribute {
    name = "pk"
    type = "S"
  }

  attribute {
    name = "sk"
    type = "S"
  }

  ttl {
    attribute_name = "expires_at"
    enabled        = true
  }

  server_side_encryption {
    enabled = true
  }

  point_in_time_recovery {
    enabled = true
  }
}
