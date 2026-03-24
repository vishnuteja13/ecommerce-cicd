variable "aws_region" {
  description = "AWS region to deploy resources"
  type        = string
  default     = "ap-south-1"
}

variable "environment" {
  description = "Deployment environment (dev/staging/prod)"
  type        = string
  default     = "production"
}

variable "project_name" {
  description = "Project name prefix for all resources"
  type        = string
  default     = "ecommerce"
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "allowed_cidr" {
  description = "Your office/home IP CIDR for restricted port access"
  type        = string
  default     = "0.0.0.0/0"  # Restrict this in production!
}

variable "public_key_path" {
  description = "Path to SSH public key"
  type        = string
  default     = "~/.ssh/id_rsa.pub"
}

variable "registry_url" {
  description = "Docker registry URL (ECR or Docker Hub)"
  type        = string
}

variable "jenkins_admin_password" {
  description = "Initial Jenkins admin password"
  type        = string
  sensitive   = true
}
