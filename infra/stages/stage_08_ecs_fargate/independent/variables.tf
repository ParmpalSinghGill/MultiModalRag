variable "project" {
  description = "Project name used for resource naming and tagging"
  type        = string
  default     = "mfrag"
}

variable "environment" {
  description = "Deployment environment (dev, staging, prod)"
  type        = string
  default     = "dev"
}

variable "region" {
  description = "AWS region for all deployed resources"
  type        = string
  default     = "ap-southeast-2"
}

variable "image_tag" {
  description = "Docker image tag for workers"
  type        = string
  default     = "latest"
}
