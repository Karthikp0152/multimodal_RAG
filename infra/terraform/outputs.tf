# Values Terraform prints after `apply` (and on `terraform output`).
# In a new account, copy github_role_arn and instance_id into the GitHub repo variables.

output "account_id" {
  description = "The AWS account Terraform is working in"
  value       = local.account_id
}

output "site_url" {
  description = "The public website address"
  value       = "https://${aws_cloudfront_distribution.site.domain_name}"
}

output "instance_id" {
  description = "GitHub variable INSTANCE_ID"
  value       = aws_instance.rag_server.id
}

output "github_role_arn" {
  description = "GitHub variable AWS_ROLE_ARN"
  value       = aws_iam_role.github_deploy.arn
}

output "distribution_id" {
  description = "CloudFront distribution ID (the distribution_id variable should match this)"
  value       = aws_cloudfront_distribution.site.id
}
