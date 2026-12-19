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

variable "document_suffixes" {
  description = "List of file extensions to trigger ingestion on S3 upload"
  type        = list(string)
  default     = [".pdf", ".docx", ".pptx", ".xlsx", ".png", ".jpg"]
}

variable "vpc_cidr" {
  description = "CIDR block for the Virtual Private Cloud (VPC)"
  type        = string
  default     = "10.0.0.0/16"
}

variable "image_tag" {
  description = "Docker image tag for workers and API containers"
  type        = string
  default     = "latest"
}

variable "opensearch_index" {
  description = "Name of the OpenSearch index for document embeddings"
  type        = string
  default     = "multimodal_rag_finance"
}
