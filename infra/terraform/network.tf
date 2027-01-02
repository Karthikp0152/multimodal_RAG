# Network: the server's firewall. Only CloudFront may reach it, on port 80. No SSH.

data "aws_vpc" "default" {
  default = true
}

# AWS keeps this list of CloudFront's IP ranges up to date.
data "aws_ec2_managed_prefix_list" "cloudfront" {
  name = "com.amazonaws.global.cloudfront.origin-facing"
}

resource "aws_security_group" "rag_web" {
  name        = "rag-web-sg"
  description = "Web traffic to RAG server"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description     = ""
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    prefix_list_ids = [data.aws_ec2_managed_prefix_list.cloudfront.id]
  }

  # The server may reach anything outbound (ECR, Parameter Store, Gemini, SSM).
  egress {
    description = ""
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}
