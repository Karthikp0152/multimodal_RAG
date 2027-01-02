# Values Terraform prints after `apply` (and on `terraform output`).

output "account_id" {
  description = "The AWS account Terraform is working in"
  value       = data.aws_caller_identity.current.account_id
}
