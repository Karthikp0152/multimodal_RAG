# EC2: the server that runs the app's Docker container.

resource "aws_instance" "rag_server" {
  ami                    = var.ami_id
  instance_type          = "m7i-flex.large"   # Intel, 8 GB; allowed on the Free plan (t4g.large wasn't)
  iam_instance_profile   = aws_iam_instance_profile.rag_ec2.name
  vpc_security_group_ids = [aws_security_group.rag_web.id]
  # No key pair: login is through SSM Session Manager. Subnet: the default VPC's (AWS picks it).

  # Runs once at first boot: install Docker and start it on every boot.
  user_data = "#!/bin/bash\ndnf install -y docker\nsystemctl enable --now docker\nusermod -aG docker ec2-user"

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"   # IMDSv2 only (safer instance metadata)
    http_put_response_hop_limit = 2            # lets containers reach the metadata service
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = 30                 # image (~4 GB unpacked) + Docker working space
    iops                  = 3000
    throughput            = 125
    delete_on_termination = true
  }

  tags = {
    Name = "rag-server"
  }

  lifecycle {
    # Newer Amazon Linux images shouldn't replace the running server;
    # a new image is a deliberate rebuild, not a side effect of a plan.
    ignore_changes = [ami]
  }
}
