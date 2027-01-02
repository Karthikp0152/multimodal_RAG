# Inputs. Defaults match the current setup; a different account or environment can override them.

variable "region" {
  description = "AWS region for everything except CloudFront (which is global)"
  type        = string
  default     = "us-east-2"
}

variable "instance_id" {
  description = "The EC2 server's ID (temporary input until the server itself is imported)"
  type        = string
  default     = "i-0c92efa9231000532"
}

variable "distribution_id" {
  description = "The CloudFront distribution's ID (temporary input until it is imported)"
  type        = string
  default     = "E1EUK2W0P16UB6"
}

variable "web_bucket_name" {
  description = "S3 bucket holding the chat page (bucket names are global, so a new account needs a new one)"
  type        = string
  default     = "multimodal-rag-web-karthikp0152"
}

variable "github_oidc_subject" {
  description = "Which GitHub repo + branch may use the deploy role (GitHub's sub claim, with owner/repo IDs)"
  type        = string
  default     = "repo:Karthikp0152@229173463/multimodal_RAG@1285776663:ref:refs/heads/deploy"
}

variable "budget_email" {
  description = "Where budget alerts are emailed. Set in terraform.tfvars (kept out of Git)."
  type        = string
}
