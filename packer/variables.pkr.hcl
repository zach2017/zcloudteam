variable "source_ami" {
  type        = string
  description = "Base AL2023 AMI id (resolved from SSM at build time)."
}

variable "region" {
  type        = string
  default     = "us-east-1"
  description = "AWS region to build in."
}

variable "instance_type" {
  type        = string
  default     = "t3.medium"
  description = "Instance type used for the build."
}

variable "ami_name_prefix" {
  type        = string
  default     = "custom-al2023"
  description = "Prefix for the resulting AMI name."
}

variable "ssh_username" {
  type        = string
  default     = "ec2-user"
  description = "SSH user for the AL2023 base image."
}
