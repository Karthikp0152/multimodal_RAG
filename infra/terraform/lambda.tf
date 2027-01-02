# Lambda: rag-start wakes the server and points CloudFront at its new address.

# Zip the code in lambda/rag_start/ (the archive provider does this on every plan).
data "archive_file" "rag_start" {
  type        = "zip"
  source_dir  = "${path.module}/lambda/rag_start"
  output_path = "${path.module}/.build/rag_start.zip"
}

resource "aws_lambda_function" "rag_start" {
  function_name    = "rag-start"
  role             = aws_iam_role.rag_start.arn
  runtime          = "python3.15"
  architectures    = ["arm64"]   # plain Python + boto3, cheaper on ARM
  handler          = "lambda_function.lambda_handler"
  memory_size      = 128
  timeout          = 180         # starting the server takes 30-90 s
  filename         = data.archive_file.rag_start.output_path
  source_code_hash = data.archive_file.rag_start.output_base64sha256

  environment {
    variables = {
      INSTANCE_ID     = aws_instance.rag_server.id
      DISTRIBUTION_ID = var.distribution_id   # an input, not a reference (see variables.tf)
      ORIGIN_ID       = "rag-ec2"
    }
  }

  logging_config {
    log_format = "Text"
    log_group  = aws_cloudwatch_log_group.rag_start.name
  }
}

# Permission to write its own logs (the Lambda console created this policy).
resource "aws_iam_policy" "rag_start_logging" {
  name = "AWSLambdaBasicExecutionRole-7a44702b-4c23-4caa-b964-a0dce91ac916"
  path = "/service-role/"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = "logs:CreateLogGroup"
        Resource = "arn:aws:logs:${var.region}:${local.account_id}:*"
      },
      {
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = ["${aws_cloudwatch_log_group.rag_start.arn}:*"]
      },
    ]
  })
}

resource "aws_iam_role_policy_attachment" "rag_start_logging" {
  role       = aws_iam_role.rag_start.name
  policy_arn = aws_iam_policy.rag_start_logging.arn
}

# A public HTTPS address for the function (reached by visitors only through CloudFront's /launch).
resource "aws_lambda_function_url" "rag_start" {
  function_name      = aws_lambda_function.rag_start.function_name
  authorization_type = "NONE"
  invoke_mode        = "BUFFERED"
}

# "Anyone may call this function, but only through its Function URL."
resource "aws_lambda_permission" "url_public" {
  statement_id           = "FunctionURLAllowPublicAccess"
  function_name          = aws_lambda_function.rag_start.function_name
  action                 = "lambda:InvokeFunctionUrl"
  principal              = "*"
  function_url_auth_type = "NONE"
}

resource "aws_lambda_permission" "url_invoke" {
  statement_id             = "FunctionURLAllowInvokeAction"
  function_name            = aws_lambda_function.rag_start.function_name
  action                   = "lambda:InvokeFunction"
  principal                = "*"
  invoked_via_function_url = true
}
