output "bucket_name" {
  description = "The globally unique name of the S3 bucket created"
  value       = aws_s3_bucket.documents.bucket
}

output "bucket_arn" {
  description = "The Amazon Resource Name (ARN) of the bucket"
  value       = aws_s3_bucket.documents.arn
}

output "aws_region" {
  description = "AWS region where resources are deployed"
  value       = var.region
}
