output "instance_public_ip" {
  value = aws_instance.app_server.public_ip
  description = "Public IP of the EC2 instance"
}

output "s3_bucket_name" {
  value = aws_s3_bucket.app_bucket.bucket
  description = "S3 bucket name created for the demo"
}

