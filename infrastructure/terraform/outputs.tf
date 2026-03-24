output "jenkins_public_ip" {
  description = "Public IP of Jenkins/CI server"
  value       = aws_eip.jenkins.public_ip
}

output "jenkins_url" {
  description = "Jenkins UI URL"
  value       = "http://${aws_eip.jenkins.public_ip}:8080"
}

output "grafana_url" {
  description = "Grafana dashboard URL"
  value       = "http://${aws_eip.jenkins.public_ip}:3000"
}

output "prometheus_url" {
  description = "Prometheus URL"
  value       = "http://${aws_eip.jenkins.public_ip}:9090"
}

output "ecr_repositories" {
  description = "ECR repository URLs for all microservices"
  value       = { for k, v in aws_ecr_repository.services : k => v.repository_url }
}

output "s3_artifacts_bucket" {
  description = "S3 bucket for build artifacts"
  value       = aws_s3_bucket.artifacts.bucket
}

output "ssh_command" {
  description = "SSH command to connect to the server"
  value       = "ssh -i ~/.ssh/id_rsa ubuntu@${aws_eip.jenkins.public_ip}"
}
