# Operations: settings, logs, cost controls (idle stop, nightly stop, budget).

# Non-secret app setting. The Gemini key is deliberately NOT managed here:
# Terraform keeps everything it manages in its state file, so secrets stay out.
resource "aws_ssm_parameter" "llm_provider" {
  name  = "/multimodal-rag/LLM_PROVIDER"
  type  = "String"
  value = "gemini"
}

resource "aws_cloudwatch_log_group" "rag_start" {
  name              = "/aws/lambda/rag-start"
  retention_in_days = 7
}

# Stop the server after 30 idle minutes (CPU <= 5% for 6 x 5 min).
resource "aws_cloudwatch_metric_alarm" "idle_stop" {
  alarm_name          = "rag-server-idle-stop"
  alarm_description   = "Alarm on instance ${aws_instance.rag_server.id}: Triggered when CPUUtilization <= 5 for 6 consecutive 5-minute periods."
  namespace           = "AWS/EC2"
  metric_name         = "CPUUtilization"
  dimensions          = { InstanceId = aws_instance.rag_server.id }
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 6
  comparison_operator = "LessThanOrEqualToThreshold"
  threshold           = 5
  treat_missing_data  = "missing"
  alarm_actions       = ["arn:aws:automate:${var.region}:ec2:stop"]
}

# Safety net: stop the server every night at 11 pm Phoenix time.
resource "aws_scheduler_schedule" "nightly_stop" {
  name                         = "rag-server-nightly-stop"
  group_name                   = "default"
  schedule_expression          = "cron(0 23 * * ? *)"
  schedule_expression_timezone = "America/Phoenix"

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = "arn:aws:scheduler:::aws-sdk:ec2:stopInstances"
    role_arn = aws_iam_role.scheduler.arn
    input    = jsonencode({ InstanceIds = [aws_instance.rag_server.id] })

    retry_policy {
      maximum_event_age_in_seconds = 86400
      maximum_retry_attempts       = 0
    }
  }
}

# $15/month, counting real spend (credits excluded), emails at 80% actual and 100% forecast.
resource "aws_budgets_budget" "monthly" {
  name              = "RAG monthly cost budget"
  budget_type       = "COST"
  limit_amount      = "15.0"
  limit_unit        = "USD"
  time_unit         = "MONTHLY"
  time_period_start = "2026-12-01_00:00"
  metrics           = ["UnblendedCost"]   # required with filter_expression; matches "Aggregate costs by: Unblended"

  filter_expression {
    not {
      dimensions {
        key    = "RECORD_TYPE"
        values = ["Credit"]
      }
    }
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    notification_type          = "ACTUAL"
    threshold                  = 80
    threshold_type             = "PERCENTAGE"
    subscriber_email_addresses = [var.budget_email]
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    notification_type          = "FORECASTED"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    subscriber_email_addresses = [var.budget_email]
  }
}
