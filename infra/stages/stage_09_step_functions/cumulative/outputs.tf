output "state_machine_arn" {
  description = "ARN of the Step Functions Ingestion State Machine"
  value       = aws_sfn_state_machine.ingest.arn
}

output "pipe_name" {
  description = "Name of the EventBridge Pipe connecting SQS to Step Functions"
  value       = aws_pipes_pipe.ingest.name
}

output "pipe_arn" {
  description = "ARN of the EventBridge Pipe"
  value       = aws_pipes_pipe.ingest.arn
}

output "ecs_cluster_name" {
  value = aws_ecs_cluster.main.name
}
