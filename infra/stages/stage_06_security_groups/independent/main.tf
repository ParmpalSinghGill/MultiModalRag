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
      Stage       = "stage-06-sg-independent"
    }
  }
}

locals {
  prefix = "${var.project}-${var.environment}"

  security_groups = {
    vpc_link   = "API Gateway VPC Link"
    alb        = "Internal application load balancer"
    api        = "FastAPI tasks"
    worker     = "Ingestion tasks"
    opensearch = "OpenSearch domain"
    redis      = "Redis cache"
    ops        = "OpenSearch operations Lambda"
  }

  security_group_flows = {
    vpc_link_to_alb      = { from = "vpc_link", to = "alb", port = 80 }
    ops_to_alb           = { from = "ops", to = "alb", port = 80 }
    alb_to_api           = { from = "alb", to = "api", port = 8000 }
    api_to_opensearch    = { from = "api", to = "opensearch", port = 443 }
    worker_to_opensearch = { from = "worker", to = "opensearch", port = 443 }
    ops_to_opensearch    = { from = "ops", to = "opensearch", port = 443 }
    api_to_redis         = { from = "api", to = "redis", port = 6379 }
  }
}

# Minimal VPC required to anchor the Security Groups
resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true
  tags                 = { Name = "${local.prefix}-standalone" }
}

# ---------------------------------------------------------------------------
# Independent Zero-Trust Security Groups & Ingress/Egress Flows
# Learn AWS Security Group micro-segmentation in complete isolation!
# ZERO S3, ZERO DynamoDB, ZERO KMS, ZERO SQS!
# ---------------------------------------------------------------------------

# 1. Create each Security Group with zero inbound rules by default
resource "aws_security_group" "all" {
  for_each    = local.security_groups
  name        = "${local.prefix}-${replace(each.key, "_", "-")}-standalone"
  description = each.value
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "${local.prefix}-${replace(each.key, "_", "-")}-standalone" }
}

# 2. Outbound Egress rules connecting pairs of Security Groups
resource "aws_vpc_security_group_egress_rule" "flows" {
  for_each                     = local.security_group_flows
  security_group_id            = aws_security_group.all[each.value.from].id
  referenced_security_group_id = aws_security_group.all[each.value.to].id
  from_port                    = each.value.port
  to_port                      = each.value.port
  ip_protocol                  = "tcp"
  description                  = "${each.key} egress"
}

# 3. Inbound Ingress rules allowing only designated callers
resource "aws_vpc_security_group_ingress_rule" "flows" {
  for_each                     = local.security_group_flows
  security_group_id            = aws_security_group.all[each.value.to].id
  referenced_security_group_id = aws_security_group.all[each.value.from].id
  from_port                    = each.value.port
  to_port                      = each.value.port
  ip_protocol                  = "tcp"
  description                  = "${each.key} ingress"
}

# 4. Outbound HTTPS (port 443) for API & Worker to talk to AWS Services
resource "aws_vpc_security_group_egress_rule" "api_https" {
  security_group_id = aws_security_group.all["api"].id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  description       = "HTTPS to AWS APIs"
}

resource "aws_vpc_security_group_egress_rule" "worker_https" {
  security_group_id = aws_security_group.all["worker"].id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  description       = "HTTPS to AWS APIs"
}
