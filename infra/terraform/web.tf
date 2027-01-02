# Web tier: the private S3 bucket for the chat page, and CloudFront in front of everything.

# ---------------------------------------------------------------------------
# S3: holds index.html and robots.txt. Private; only this CloudFront distribution may read it.
# ---------------------------------------------------------------------------

resource "aws_s3_bucket" "web" {
  bucket = var.web_bucket_name
}

resource "aws_s3_bucket_public_access_block" "web" {
  bucket                  = aws_s3_bucket.web.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_policy" "web" {
  bucket = aws_s3_bucket.web.id

  # Written by CloudFront's console when Origin Access Control was set up.
  policy = jsonencode({
    Version = "2008-10-17"
    Id      = "PolicyForCloudFrontPrivateContent"
    Statement = [{
      Sid       = "AllowCloudFrontServicePrincipal"
      Effect    = "Allow"
      Principal = { Service = "cloudfront.amazonaws.com" }
      Action    = "s3:GetObject"
      Resource  = "${aws_s3_bucket.web.arn}/*"
      Condition = { ArnLike = { "AWS:SourceArn" = aws_cloudfront_distribution.site.arn } }
    }]
  })
}

# ---------------------------------------------------------------------------
# CloudFront: one HTTPS address. "/" -> S3, "/api/*" -> EC2, "/launch" -> rag-start Lambda
# ---------------------------------------------------------------------------

# CloudFront's "badge" for signing requests to the private bucket.
resource "aws_cloudfront_origin_access_control" "web" {
  name                              = "oac-multimodal-rag-web-karthikp0152.s3.us-east-2.ama-mxjpct3oi85"
  description                       = "Created by CloudFront"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# AWS-managed policies, looked up by name instead of pasting their IDs.
data "aws_cloudfront_cache_policy" "optimized" {
  name = "Managed-CachingOptimized"
}
data "aws_cloudfront_cache_policy" "disabled" {
  name = "Managed-CachingDisabled"
}
data "aws_cloudfront_origin_request_policy" "all_viewer_except_host" {
  name = "Managed-AllViewerExceptHostHeader"
}

locals {
  s3_origin_id = "multimodal-rag-web-karthikp0152.s3.us-east-2.amazonaws.com-mxjp6fxlozz"   # name the console gave it
  # The Function URL without "https://" and the trailing "/": CloudFront wants just the host.
  launch_origin_domain = trimsuffix(replace(aws_lambda_function_url.rag_start.function_url, "https://", ""), "/")
}

resource "aws_cloudfront_distribution" "site" {
  enabled             = true
  default_root_object = "index.html"
  is_ipv6_enabled     = true
  http_version        = "http2"
  price_class         = "PriceClass_All"

  # Origin 1: the private S3 bucket (the page)
  origin {
    origin_id                = local.s3_origin_id
    domain_name              = aws_s3_bucket.web.bucket_regional_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.web.id
  }

  # Origin 2: the EC2 server (the API). Its public DNS changes on every start;
  # the rag-start Lambda rewrites this at runtime (see lifecycle below).
  origin {
    origin_id   = "rag-ec2"
    domain_name = "ec2-3-16-148-81.us-east-2.compute.amazonaws.com"

    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "http-only"   # no certificate on the server without a domain
      origin_ssl_protocols   = ["SSLv3", "TLSv1", "TLSv1.1", "TLSv1.2"]
    }
  }

  # Origin 3: the rag-start Lambda's Function URL (the "wake up" button)
  origin {
    origin_id   = "rag-launch"
    domain_name = local.launch_origin_domain

    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "https-only"
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }

  # Everything else -> S3 (cached)
  default_cache_behavior {
    target_origin_id       = local.s3_origin_id
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    compress               = true
    cache_policy_id        = data.aws_cloudfront_cache_policy.optimized.id
  }

  # /api/* -> EC2 (never cached; all methods, since /api/ask is a POST)
  ordered_cache_behavior {
    path_pattern             = "/api/*"
    target_origin_id         = "rag-ec2"
    viewer_protocol_policy   = "redirect-to-https"
    allowed_methods          = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
    cached_methods           = ["GET", "HEAD"]
    compress                 = true
    cache_policy_id          = data.aws_cloudfront_cache_policy.disabled.id
    origin_request_policy_id = data.aws_cloudfront_origin_request_policy.all_viewer_except_host.id
  }

  # /launch -> rag-start Lambda (never cached; Host header must not be forwarded)
  ordered_cache_behavior {
    path_pattern             = "/launch"
    target_origin_id         = "rag-launch"
    viewer_protocol_policy   = "redirect-to-https"
    allowed_methods          = ["GET", "HEAD"]
    cached_methods           = ["GET", "HEAD"]
    compress                 = true
    cache_policy_id          = data.aws_cloudfront_cache_policy.disabled.id
    origin_request_policy_id = data.aws_cloudfront_origin_request_policy.all_viewer_except_host.id
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true   # free *.cloudfront.net HTTPS
  }

  tags = {
    Name = "rag-site"
  }

  lifecycle {
    # The rag-start Lambda changes the rag-ec2 origin's address on every server start.
    # Without this, every `terraform apply` would point CloudFront back at a dead address.
    ignore_changes = [origin]
  }
}
