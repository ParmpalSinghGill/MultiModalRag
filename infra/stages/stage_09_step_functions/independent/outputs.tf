output "state_machine_arn" {
  description = "ARN of the Step Functions State Machine"
  value       = aws_sfn_state_machine.ingest.arn
}

output "pipe_name" {
  description = "Name of the EventBridge Pipe"
  value       = aws_pipes_pipe.ingest.name
}

output "trigger_queue_url" {
  description = "URL of the SQS queue that triggers the pipeline via EventBridge Pipe"
  value       = aws_sqs_queue.pipe_trigger.url
}
