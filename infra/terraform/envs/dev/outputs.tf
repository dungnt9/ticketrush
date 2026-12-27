output "region" {
  value = var.region
}

output "cluster_name" {
  description = "Use with: aws eks update-kubeconfig --name <cluster_name> --region <region>"
  value       = module.eks.cluster_name
}

output "ecr_repository_urls" {
  description = "Push images here (Jenkins), and set them in the Helm values for EKS."
  value       = { for name, repo in aws_ecr_repository.app : name => repo.repository_url }
}

output "db_endpoint" {
  description = "Hostname for database.host in the Helm values for EKS."
  value       = module.db.db_instance_address
}

output "db_master_secret_arn" {
  description = "Secrets Manager secret holding the generated database password."
  value       = module.db.db_instance_master_user_secret_arn
}
