output "vpc_id" {
  description = "ID of the VPC"
  value       = aws_vpc.main.id
}

output "security_group_ids" {
  description = "Map of all security group names to their IDs"
  value       = { for k, v in aws_security_group.all : k => v.id }
}

output "api_security_group_id" {
  value = aws_security_group.all["api"].id
}

output "opensearch_security_group_id" {
  value = aws_security_group.all["opensearch"].id
}
