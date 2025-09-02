provider "aws" {
  region = var.aws_region
}

# Use the default VPC (simple for practice)
data "aws_vpc" "default" {
  default = true
}

data "aws_subnet_ids" "default" {
  vpc_id = data.aws_vpc.default.id
}

# Find a recent Amazon Linux 2 AMI
data "aws_ami" "amazon_linux_2" {
  most_recent = true
  owners      = ["137112412989"]
  filter {
    name   = "name"
    values = ["amzn2-ami-hvm-*-x86_64-gp2"]
  }
}

# Keypair (read your local public key content)
resource "aws_key_pair" "deployer" {
  key_name   = var.key_name
  public_key = file(var.public_key_path)
}

# Random suffix for global-unique bucket name
resource "random_integer" "suffix" {
  min = 10000
  max = 99999
}

# S3 bucket (private by default)
resource "aws_s3_bucket" "app_bucket" {
  bucket        = "${var.bucket_prefix}-${random_integer.suffix.result}"
  force_destroy = true

  tags = {
    Name = "DevOpsDemoBucket"
    Env  = "dev"
  }
}

# IAM role for EC2 (assume role)
data "aws_iam_policy_document" "ec2_assume_role" {
  statement {
    effect = "Allow"
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
    actions = ["sts:AssumeRole"]
  }
}

resource "aws_iam_role" "ec2_role" {
  name               = "devops-demo-ec2-role"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume_role.json
}

# IAM inline policy: restrict to only this bucket
resource "aws_iam_role_policy" "ec2_s3_policy" {
  name = "ec2-s3-access"
  role = aws_iam_role.ec2_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = ["s3:ListBucket"]
        Resource = [aws_s3_bucket.app_bucket.arn]
      },
      {
        Effect = "Allow"
        Action = ["s3:GetObject","s3:PutObject","s3:DeleteObject"]
        Resource = ["${aws_s3_bucket.app_bucket.arn}/*"]
      }
    ]
  })
}

resource "aws_iam_instance_profile" "ec2_instance_profile" {
  name = "devops-demo-ec2-profile"
  role = aws_iam_role.ec2_role.name
}

# Security group: HTTP and SSH (for learning only; narrow SSH in production)
resource "aws_security_group" "app_sg" {
  name        = "devops-demo-sg"
  description = "Allow HTTP and SSH"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]  # change to your_ip/32 for better security
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "devops-demo-sg"
  }
}

# EC2 instance with a simple Flask app that lists bucket objects
resource "aws_instance" "app_server" {
  ami                    = data.aws_ami.amazon_linux_2.id
  instance_type          = var.instance_type
  key_name               = aws_key_pair.deployer.key_name
  subnet_id              = data.aws_subnet_ids.default.ids[0]
  iam_instance_profile   = aws_iam_instance_profile.ec2_instance_profile.name
  vpc_security_group_ids = [aws_security_group.app_sg.id]

  user_data = <<-EOF
              #!/bin/bash
              yum update -y
              yum install -y python3 git
              python3 -m pip install --upgrade pip
              pip3 install flask boto3

              mkdir -p /home/ec2-user/app
              cat > /home/ec2-user/app/app.py <<'PY'
              from flask import Flask, jsonify
              import boto3, os
              app = Flask(__name__)
              BUCKET = os.environ.get("APP_BUCKET")
              s3 = boto3.client('s3', region_name=os.environ.get("AWS_REGION","${var.aws_region}"))

              @app.route("/")
              def index():
                  try:
                      resp = s3.list_objects_v2(Bucket=BUCKET, MaxKeys=10)
                      objects = [o['Key'] for o in resp.get('Contents', [])] if resp.get('KeyCount',0) > 0 else []
                  except Exception as e:
                      objects = ["ERROR: " + str(e)]
                  return jsonify(message="Hello from EC2 Flask app", bucket=BUCKET, objects=objects)

              if __name__ == "__main__":
                  app.run(host="0.0.0.0", port=80)
              PY

              echo "export APP_BUCKET=${aws_s3_bucket.app_bucket.bucket}" >> /etc/profile.d/app_env.sh
              echo "export AWS_REGION=${var.aws_region}" >> /etc/profile.d/app_env.sh
              chmod +x /etc/profile.d/app_env.sh
              nohup python3 /home/ec2-user/app/app.py > /home/ec2-user/app.log 2>&1 &
              EOF

  tags = {
    Name = "devops-demo-ec2"
  }
}

