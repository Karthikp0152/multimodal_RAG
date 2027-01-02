# Connects Terraform to AWS, and tells it where to keep its state.

terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"   # the AWS provider plugin, downloaded by `terraform init`
      version = "~> 6.0"          # any 6.x version
    }
    archive = {
      source  = "hashicorp/archive"   # zips the Lambda's code
      version = "~> 2.4"
    }
  }

  # Remote state: Terraform's memory lives in S3, not on this laptop or in Git.
  backend "s3" {
    bucket       = "multimodal-rag-tfstate-karthikp0152"
    key          = "multimodal-rag/terraform.tfstate"   # the file's path inside the bucket
    region       = "us-east-2"
    encrypt      = true
    use_lockfile = true   # a lock file in S3 stops two people/runs changing things at once
  }
}

provider "aws" {
  region = var.region

  # Every resource Terraform manages gets this tag automatically (cleanup, cost tracking).
  default_tags {
    tags = {
      Project = "multimodal-rag"
    }
  }
}

# Facts about the account we're logged into (used to build ARNs without typing the account ID).
data "aws_caller_identity" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
}
