# Import blocks: "these existing AWS resources should be managed by Terraform".
# Batch A: IAM, security group, a Parameter Store setting, log group, alarm, schedule, budget.
# `terraform plan -generate-config-out=generated.tf` reads each one from AWS and writes its code.
# After a successful apply these blocks can be deleted (they only matter once).

# --- IAM: GitHub Actions deploy access (OIDC) ---
import {
  to = aws_iam_openid_connect_provider.github
  id = "arn:aws:iam::327936092106:oidc-provider/token.actions.githubusercontent.com"
}
import {
  to = aws_iam_role.github_deploy
  id = "github-deploy"
}
import {
  to = aws_iam_role_policy.github_deploy
  id = "github-deploy:deploy-multimodal-rag"
}

# --- IAM: the EC2 server's role ---
import {
  to = aws_iam_role.rag_ec2
  id = "rag-ec2-role"
}
import {
  to = aws_iam_instance_profile.rag_ec2
  id = "rag-ec2-role"
}
import {
  to = aws_iam_role_policy_attachment.rag_ec2_ssm
  id = "rag-ec2-role/arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}
import {
  to = aws_iam_role_policy_attachment.rag_ec2_ecr
  id = "rag-ec2-role/arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
}
import {
  to = aws_iam_role_policy.rag_ec2_params
  id = "rag-ec2-role:read-multimodal-rag-params"
}

# --- IAM: the rag-start Lambda's role ---
import {
  to = aws_iam_role.rag_start
  id = "rag-start-role-nf5q4ga8"
}
import {
  to = aws_iam_role_policy.rag_start
  id = "rag-start-role-nf5q4ga8:start-rag-server-and-update-cloudfront"
}

# --- IAM: EventBridge Scheduler's role (nightly stop) ---
import {
  to = aws_iam_role.scheduler
  id = "rag-scheduler-stop-role"
}
import {
  to = aws_iam_role_policy.scheduler
  id = "rag-scheduler-stop-role:stop-rag-server"
}

# --- Network ---
import {
  to = aws_security_group.rag_web
  id = "sg-0d22b9f048b56543e"
}

# --- Settings (NOT the Gemini key: secrets stay out of Terraform code and state) ---
import {
  to = aws_ssm_parameter.llm_provider
  id = "/multimodal-rag/LLM_PROVIDER"
}

# --- Operations ---
import {
  to = aws_cloudwatch_log_group.rag_start
  id = "/aws/lambda/rag-start"
}
import {
  to = aws_cloudwatch_metric_alarm.idle_stop
  id = "rag-server-idle-stop"
}
import {
  to = aws_scheduler_schedule.nightly_stop
  id = "default/rag-server-nightly-stop"
}
import {
  to = aws_budgets_budget.monthly
  id = "327936092106:RAG monthly cost budget"
}
