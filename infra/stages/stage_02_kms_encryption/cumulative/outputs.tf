output "bucket_name" {
  description = "The globally unique name of the S3 bucket"
  value       = aws_s3_bucket.documents.bucket
}

output "kms_key_arn" {
  description = "The Amazon Resource Name (ARN) of the KMS key"
  value       = aws_kms_key.main.arn
}

output "kms_key_id" {
  description = "The globally unique ID of the KMS key"
  value       = aws_kms_key.main.key_id
}

output "kms_alias_name" {
  description = "Friendly alias name for the KMS key"
  value       = aws_kms_alias.main.name
}
