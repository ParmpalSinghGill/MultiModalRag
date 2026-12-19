output "ecs_cluster_name" {
  value = aws_ecs_cluster.main.name
}

output "ecs_cluster_arn" {
  value = aws_ecs_cluster.main.arn
}

output "parse_task_definition_arn" {
  description = "ARN of the Docling document parsing task definition"
  value       = aws_ecs_task_definition.parse.arn
}

output "index_task_definition_arn" {
  description = "ARN of the embeddings indexing task definition"
  value       = aws_ecs_task_definition.index.arn
}

output "worker_log_group" {
  value = aws_cloudwatch_log_group.ecs_worker.name
}
