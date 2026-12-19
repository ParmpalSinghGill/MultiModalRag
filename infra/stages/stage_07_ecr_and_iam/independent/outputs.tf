output "api_ecr_repository_url" {
  description = "ECR Docker repository URL for the FastAPI image"
  value       = aws_ecr_repository.api.repository_url
}

output "worker_ecr_repository_url" {
  description = "ECR Docker repository URL for the worker image"
  value       = aws_ecr_repository.worker.repository_url
}

output "ecs_execution_role_arn" {
  description = "ARN of the ECS Task Execution Role"
  value       = aws_iam_role.ecs_execution.arn
}

output "api_task_role_arn" {
  description = "ARN of the API Task IAM Role"
  value       = aws_iam_role.api_task.arn
}

output "worker_task_role_arn" {
  description = "ARN of the Worker Task IAM Role"
  value       = aws_iam_role.worker_task.arn
}
