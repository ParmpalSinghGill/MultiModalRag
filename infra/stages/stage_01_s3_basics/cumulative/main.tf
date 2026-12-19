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
      Stage       = "stage-01-s3-basics"
    }
  }
}

# Fetch the current AWS Account ID so our bucket name is guaranteed to be globally unique
data "aws_caller_identity" "current" {}

locals {
  prefix      = "${var.project}-${var.environment}"
  bucket_name = "${local.prefix}-documents-${data.aws_caller_identity.current.account_id}"
}

# 1. The Core S3 Bucket Resource
resource "aws_s3_bucket" "documents" {
  bucket        = local.bucket_name
  force_destroy = true
}

# 2. Versioning: Protects against accidental overwrites or deletes
resource "aws_s3_bucket_versioning" "documents" {
  bucket = aws_s3_bucket.documents.id
  versioning_configuration {
    status = "Enabled"
  }
}

# 3. Server-Side Encryption: Encrypt all objects by default using AES256
resource "aws_s3_bucket_server_side_encryption_configuration" "documents" {
  bucket = aws_s3_bucket.documents.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# 4. Public Access Block: Best-practice security ensuring no public access
resource "aws_s3_bucket_public_access_block" "documents" {
  bucket                  = aws_s3_bucket.documents.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# 5. Bucket Policy: Force HTTPS (TLS) for all operations
resource "aws_s3_bucket_policy" "documents" {
  bucket = aws_s3_bucket.documents.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "DenyInsecureTransport"
      Effect    = "Deny"
      Principal = "*"
      Action    = "s3:*"
      Resource  = [aws_s3_bucket.documents.arn, "${aws_s3_bucket.documents.arn}/*"]
      Condition = {
        Bool = {
          "aws:SecureTransport" = "false"
        }
      }
    }]
  })
}
