# Inputs. Defaults match the current setup; a different account or environment can override them.

variable "region" {
  description = "AWS region for everything except CloudFront (which is global)"
  type        = string
  default     = "us-east-2"
}
