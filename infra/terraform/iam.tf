# IAM: who can do what. Four roles, each with only the permissions it needs.

# ---------------------------------------------------------------------------
# GitHub Actions -> AWS (OIDC): the deploy pipeline's keyless access
# ---------------------------------------------------------------------------

resource "aws_iam_openid_connect_provider" "github" {
  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = ["ab9d0263244dd0326eb67015705a667e79cfe998"]
}

resource "aws_iam_role" "github_deploy" {
  name        = "github-deploy"
  description = "Used by GitHub Actions (deploy branch) to build and deploy multimodal RAG"

  # Only this repo's deploy branch, presenting a GitHub-signed token meant for AWS STS.
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          "token.actions.githubusercontent.com:sub" = var.github_oidc_subject
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "github_deploy" {
  name = "deploy-multimodal-rag"
  role = aws_iam_role.github_deploy.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "LogInToECR"
        Effect   = "Allow"
        Action   = "ecr:GetAuthorizationToken"
        Resource = "*"
      },
      {
        Sid    = "PushImagesToRagApp"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:PutImage",
          "ecr:BatchGetImage",
          "ecr:DescribeImages",
        ]
        Resource = aws_ecr_repository.rag_app.arn
      },
      {
        Sid      = "WakeTheServer"
        Effect   = "Allow"
        Action   = "lambda:InvokeFunction"
        Resource = aws_lambda_function.rag_start.arn
      },
      {
        Sid    = "CheckServerAndCommandStatus"
        Effect = "Allow"
        Action = [
          "ec2:DescribeInstances",
          "ssm:DescribeInstanceInformation",
          "ssm:GetCommandInvocation",
          "ssm:ListCommandInvocations",
        ]
        Resource = "*"
      },
      {
        Sid    = "SendDeployCommandToRagServer"
        Effect = "Allow"
        Action = "ssm:SendCommand"
        Resource = [
          aws_instance.rag_server.arn,
          "arn:aws:ssm:${var.region}::document/AWS-RunShellScript",
        ]
      },
      {
        Sid      = "UploadThePage"
        Effect   = "Allow"
        Action   = "s3:PutObject"
        Resource = "${aws_s3_bucket.web.arn}/*"
      },
      {
        Sid      = "ClearCloudFrontCache"
        Effect   = "Allow"
        Action   = "cloudfront:CreateInvalidation"
        Resource = aws_cloudfront_distribution.site.arn
      },
    ]
  })
}

# ---------------------------------------------------------------------------
# The EC2 server's role: pull images, read its settings, allow Session Manager
# ---------------------------------------------------------------------------

resource "aws_iam_role" "rag_ec2" {
  name        = "rag-ec2-role"
  description = "Allows EC2 instances to call AWS services on your behalf."

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_instance_profile" "rag_ec2" {
  name = "rag-ec2-role"
  role = aws_iam_role.rag_ec2.name
}

resource "aws_iam_role_policy_attachment" "rag_ec2_ssm" {
  role       = aws_iam_role.rag_ec2.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy_attachment" "rag_ec2_ecr" {
  role       = aws_iam_role.rag_ec2.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
}

resource "aws_iam_role_policy" "rag_ec2_params" {
  name = "read-multimodal-rag-params"
  role = aws_iam_role.rag_ec2.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["ssm:GetParameter", "ssm:GetParameters", "ssm:GetParametersByPath"]
      Resource = "arn:aws:ssm:${var.region}:*:parameter/multimodal-rag/*"
    }]
  })
}

# ---------------------------------------------------------------------------
# The rag-start Lambda's role: start the server, repoint CloudFront, call itself
# ---------------------------------------------------------------------------

resource "aws_iam_role" "rag_start" {
  name = "rag-start-role-nf5q4ga8"
  path = "/service-role/"   # the Lambda console created it here

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "rag_start" {
  name = "start-rag-server-and-update-cloudfront"
  role = aws_iam_role.rag_start.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "SeeServerState"
        Effect   = "Allow"
        Action   = "ec2:DescribeInstances"
        Resource = "*"
      },
      {
        Sid      = "StartOnlyTheRagServer"
        Effect   = "Allow"
        Action   = "ec2:StartInstances"
        Resource = aws_instance.rag_server.arn
      },
      {
        Sid      = "UpdateOnlyTheRagSite"
        Effect   = "Allow"
        Action   = ["cloudfront:GetDistributionConfig", "cloudfront:UpdateDistribution"]
        Resource = aws_cloudfront_distribution.site.arn
      },
      {
        Sid      = "InvokeItselfInBackground"
        Effect   = "Allow"
        Action   = "lambda:InvokeFunction"
        Resource = aws_lambda_function.rag_start.arn
      },
    ]
  })
}

# ---------------------------------------------------------------------------
# EventBridge Scheduler's role: the nightly stop
# ---------------------------------------------------------------------------

resource "aws_iam_role" "scheduler" {
  name = "rag-scheduler-stop-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "scheduler.amazonaws.com" }
      Action    = "sts:AssumeRole"
      Condition = { StringEquals = { "aws:SourceAccount" = local.account_id } }
    }]
  })
}

resource "aws_iam_role_policy" "scheduler" {
  name = "stop-rag-server"
  role = aws_iam_role.scheduler.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "ec2:StopInstances"
      Resource = aws_instance.rag_server.arn   # was a leftover placeholder (i-YOUR-INSTANCE-ID) in the console version
    }]
  })
}
