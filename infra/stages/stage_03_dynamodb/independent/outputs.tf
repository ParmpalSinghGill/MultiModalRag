output "documents_table_name" {
  description = "DynamoDB table name for document tracking"
  value       = aws_dynamodb_table.documents.name
}

output "documents_table_arn" {
  description = "DynamoDB table ARN for document tracking"
  value       = aws_dynamodb_table.documents.arn
}

output "control_table_name" {
  description = "DynamoDB table name for platform audit logs"
  value       = aws_dynamodb_table.control.name
}
