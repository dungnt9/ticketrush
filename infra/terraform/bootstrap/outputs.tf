output "state_bucket_name" {
  description = "Put this value in envs/*/backend.tf."
  value       = aws_s3_bucket.state.id
}
