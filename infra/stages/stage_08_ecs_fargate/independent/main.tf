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
      Stage       = "stage-08-ecs-independent"
    }
  }
}

data "aws_partition" "current" {}

locals {
  prefix    = "${var.project}-${var.environment}"
  partition = data.aws_partition.current.partition
}

# ---------------------------------------------------------------------------
# Independent ECS Fargate Cluster & Task Definitions
# Learn serverless containers and task definition sizing in isolation!
# ZERO VPC, ZERO S3, ZERO DynamoDB, ZERO SQS, ZERO KMS!
# ---------------------------------------------------------------------------

# 1. CloudWatch Log Group for container logs
resource "aws_cloudwatch_log_group" "ecs_worker" {
  name              = "/aws/ecs/${local.prefix}-worker-standalone"
  retention_in_days = 30
}

# 2. Serverless ECS Cluster (Fargate & Fargate Spot)
resource "aws_ecs_cluster" "main" {
  name = "${local.prefix}-standalone"
}

resource "aws_ecs_cluster_capacity_providers" "main" {
  cluster_name       = aws_ecs_cluster.main.name
  capacity_providers = ["FARGATE", "FARGATE_SPOT"]
}

# 3. Minimal IAM Roles needed for Task Definition validation
data "aws_iam_policy_document" "ecs_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "ecs_execution" {
  name               = "${local.prefix}-ecs-exec-s8-standalone"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume.json
}

resource "aws_iam_role_policy_attachment" "ecs_execution" {
  role       = aws_iam_role.ecs_execution.name
  policy_arn = "arn:${local.partition}:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_iam_role" "worker_task" {
  name               = "${local.prefix}-worker-task-s8-standalone"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume.json
}

# 4. Worker Task Definition 1: Docling Document Parser (Heavy CPU & Memory: 4 vCPU, 16 GB RAM, 50 GB storage)
resource "aws_ecs_task_definition" "parse" {
  family                   = "${local.prefix}-parse-standalone"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 4096
  memory                   = 16384
  execution_role_arn       = aws_iam_role.ecs_execution.arn
  task_role_arn            = aws_iam_role.worker_task.arn

  ephemeral_storage {
    size_in_gib = 50
  }

  container_definitions = jsonencode([{
    name        = "worker"
    image       = "public.ecr.aws/amazonlinux/amazonlinux:latest"
    essential   = true
    stopTimeout = 120
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.ecs_worker.name
        awslogs-region        = var.region
        awslogs-stream-prefix = "worker"
      }
    }
  }])
}

# 5. Worker Task Definition 2: Indexer Task Definition (2 vCPU, 8 GB RAM, 50 GB storage)
resource "aws_ecs_task_definition" "index" {
  family                   = "${local.prefix}-index-standalone"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 2048
  memory                   = 8192
  execution_role_arn       = aws_iam_role.ecs_execution.arn
  task_role_arn            = aws_iam_role.worker_task.arn

  ephemeral_storage {
    size_in_gib = 50
  }

  container_definitions = jsonencode([{
    name        = "worker"
    image       = "public.ecr.aws/amazonlinux/amazonlinux:latest"
    essential   = true
    stopTimeout = 120
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.ecs_worker.name
        awslogs-region        = var.region
        awslogs-stream-prefix = "worker"
      }
    }
  }])
}
