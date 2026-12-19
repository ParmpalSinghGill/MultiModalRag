output "bucket_name" {
  value = aws_s3_bucket.documents.bucket
}

output "kms_key_arn" {
  value = aws_kms_key.main.arn
}

output "documents_table_name" {
  value = aws_dynamodb_table.documents.name
}

output "ingest_queue_url" {
  description = "URL of the main ingestion SQS queue"
  value       = aws_sqs_queue.ingest.url
}

output "ingest_queue_arn" {
  description = "ARN of the main ingestion SQS queue"
  value       = aws_sqs_queue.ingest.arn
}

output "dlq_url" {
  description = "URL of the Dead Letter Queue"
  value       = aws_sqs_queue.dlq.url
}
