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
      Stage       = "stage-07-ecr-iam-independent"
    }
  }
}

data "aws_partition" "current" {}

locals {
  prefix    = "${var.project}-${var.environment}"
  partition = data.aws_partition.current.partition
}

# ---------------------------------------------------------------------------
# Independent ECR Container Registries & IAM Roles
# Learn Docker image registries and least-privilege IAM roles in isolation!
# ZERO VPC, ZERO S3, ZERO DynamoDB, ZERO SQS, ZERO KMS!
# ---------------------------------------------------------------------------

# 1. Private ECR Repositories (Immutable & Automated Vulnerability Scanning)
resource "aws_ecr_repository" "api" {
  name                 = "${local.prefix}/api-standalone"
  image_tag_mutability = "IMMUTABLE"
  force_delete         = true
  image_scanning_configuration {
    scan_on_push = true
  }
}

resource "aws_ecr_repository" "worker" {
  name                 = "${local.prefix}/worker-standalone"
  image_tag_mutability = "IMMUTABLE"
  force_delete         = true
  image_scanning_configuration {
    scan_on_push = true
  }
}

# 2. Lifecycle Policy: Keep 10 most recent images
locals {
  ecr_lifecycle = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep the ten most recent images"
      selection    = { tagStatus = "any", countType = "imageCountMoreThan", countNumber = 10 }
      action       = { type = "expire" }
    }]
  })
}

resource "aws_ecr_lifecycle_policy" "api" {
  repository = aws_ecr_repository.api.name
  policy     = local.ecr_lifecycle
}

resource "aws_ecr_lifecycle_policy" "worker" {
  repository = aws_ecr_repository.worker.name
  policy     = local.ecr_lifecycle
}

# 3. ECS Task Assume Role Document
data "aws_iam_policy_document" "ecs_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

# 4. ECS Execution Role (used by AWS Fargate agent)
resource "aws_iam_role" "ecs_execution" {
  name               = "${local.prefix}-ecs-execution-standalone"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume.json
}

resource "aws_iam_role_policy_attachment" "ecs_execution" {
  role       = aws_iam_role.ecs_execution.name
  policy_arn = "arn:${local.partition}:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# 5. API Task Role (used by FastAPI backend code)
resource "aws_iam_role" "api_task" {
  name               = "${local.prefix}-api-task-standalone"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume.json
}

# 6. Worker Task Role (used by ingestion worker code)
resource "aws_iam_role" "worker_task" {
  name               = "${local.prefix}-worker-task-standalone"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume.json
}
