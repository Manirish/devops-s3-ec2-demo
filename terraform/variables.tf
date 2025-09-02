variable "aws_region" {
  description = "AWS region to deploy to"
  type        = string
  default     = "eu-central-1"
}

variable "instance_type" {
  description = "EC2 instance type (t2.micro for free tier)"
  type        = string
  default     = "t2.micro"
}

variable "key_name" {
  description = "EC2 key pair name to create in AWS"
  type        = string
  default     = "my_devops_demo_key"
}

variable "public_key_path" {
  description = "Local path to the public key file"
  type        = string
  default     = "~/.ssh/my_devops_demo.pub"
}

variable "bucket_prefix" {
  description = "Prefix for S3 bucket name; random suffix will ensure uniqueness"
  type        = string
  default     = "devops-demo-bucket"
}
