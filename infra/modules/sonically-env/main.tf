# Sonically environment template: one copy of every resource, used by staging and prod.

locals {                                                   # Named values computed once, used below as local.<name>
  chatbot_name   = "lambdachatbotai${var.name_suffix}"     # lambdachatbotai-staging / lambdachatbotai
  recommend_name = "lambdapromptai${var.name_suffix}"      # lambdapromptai-staging / lambdapromptai
}

# ===== DynamoDB =====
resource "aws_dynamodb_table" "profiles" {
  name                        = "Profiles${var.name_suffix}"   # Profiles-staging / Profiles
  billing_mode                = "PAY_PER_REQUEST"
  hash_key                    = "userId"
  table_class                 = "STANDARD"
  deletion_protection_enabled = false

  attribute {
    name = "userId"
    type = "S"
  }

  point_in_time_recovery {
    enabled = false
  }
}

# ===== Website: S3 =====
resource "aws_s3_bucket" "site" {
  bucket = "sonically-web-design${var.name_suffix}"
}

resource "aws_s3_bucket_public_access_block" "site" {
  bucket                  = aws_s3_bucket.site.id
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_policy" "site" {
  bucket = aws_s3_bucket.site.id
  policy = jsonencode({
    Version = "2008-10-17"
    Id      = "PolicyForCloudFrontPrivateContent"
    Statement = [{
      Sid       = "AllowCloudFrontServicePrincipal"
      Effect    = "Allow"
      Principal = { Service = "cloudfront.amazonaws.com" }
      Action    = "s3:GetObject"
      Resource  = "${aws_s3_bucket.site.arn}/*"
      Condition = {
        ArnLike = {
          "AWS:SourceArn" = aws_cloudfront_distribution.site.arn
        }
      }
    }]
  })
}

# ===== Website: CloudFront =====
resource "aws_cloudfront_origin_access_control" "site" {
  description                       = "Created by CloudFront"
  name                              = var.oac_name
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

resource "aws_cloudfront_distribution" "site" {
  aliases             = var.aliases
  default_root_object = "index.html"
  enabled             = true
  http_version        = "http2"
  is_ipv6_enabled     = true
  price_class         = "PriceClass_All"
  retain_on_delete    = false
  staging             = false
  tags = {
    Name = "MBSR${var.name_suffix}"                         # MBSR-staging / MBSR
  }
  wait_for_deployment = true
  web_acl_id          = var.web_acl_arn

  default_cache_behavior {
    allowed_methods        = ["GET", "HEAD"]
    cache_policy_id        = "658327ea-f89d-4fab-a63d-7e88639e58f6"
    cached_methods         = ["GET", "HEAD"]
    compress               = true
    default_ttl            = 0
    max_ttl                = 0
    min_ttl                = 0
    smooth_streaming       = false
    target_origin_id       = var.origin_id
    trusted_key_groups     = []
    trusted_signers        = []
    viewer_protocol_policy = "redirect-to-https"

    dynamic "function_association" {                       # Optional block: built once per item in for_each
      for_each = var.password_function_arn == "" ? [] : [var.password_function_arn]   # Empty list = no block (prod)
      content {
        event_type   = "viewer-request"
        function_arn = function_association.value          # The item from for_each: the function's ARN
      }
    }

    grpc_config {
      enabled = false
    }
  }

  origin {
    connection_attempts         = 3
    connection_timeout          = 10
    domain_name                 = aws_s3_bucket.site.bucket_regional_domain_name   # <bucket>.s3.us-east-1.amazonaws.com
    origin_access_control_id    = aws_cloudfront_origin_access_control.site.id
    origin_id                   = var.origin_id
    response_completion_timeout = 0
  }

  restrictions {
    geo_restriction {
      locations        = []
      restriction_type = "none"
    }
  }

  viewer_certificate {
    acm_certificate_arn            = var.certificate_arn
    cloudfront_default_certificate = false
    minimum_protocol_version       = "TLSv1.2_2025"
    ssl_support_method             = "sni-only"
  }
}

# ===== API Gateway (HTTP API) =====
resource "aws_apigatewayv2_api" "api" {
  api_key_selection_expression = "$request.header.x-api-key"
  disable_execute_api_endpoint = false
  ip_address_type              = "ipv4"
  name                         = "sonically-api${var.name_suffix}"
  protocol_type                = "HTTP"
  route_selection_expression   = "$request.method $request.path"
  cors_configuration {
    allow_credentials = false
    allow_headers     = ["content-type"]
    allow_methods     = ["OPTIONS", "POST"]
    allow_origins     = var.cors_allow_origins
    expose_headers    = []
    max_age           = var.cors_max_age
  }
}

resource "aws_apigatewayv2_integration" "chat" {
  api_id                 = aws_apigatewayv2_api.api.id
  connection_type        = "INTERNET"
  integration_method     = "POST"
  integration_type       = "AWS_PROXY"
  integration_uri        = aws_lambda_function.chatbot.arn
  payload_format_version = "2.0"
  request_parameters     = {}
  request_templates      = {}
  timeout_milliseconds   = 30000
}

resource "aws_apigatewayv2_integration" "recommend" {
  api_id                 = aws_apigatewayv2_api.api.id
  connection_type        = "INTERNET"
  integration_method     = "POST"
  integration_type       = "AWS_PROXY"
  integration_uri        = aws_lambda_function.recommend.arn
  payload_format_version = "2.0"
  request_parameters     = {}
  request_templates      = {}
  timeout_milliseconds   = 30000
}

resource "aws_apigatewayv2_route" "chat" {
  api_id               = aws_apigatewayv2_api.api.id
  api_key_required     = false
  authorization_scopes = []
  authorization_type   = "NONE"
  request_models       = {}
  route_key            = "POST /chat"
  target               = "integrations/${aws_apigatewayv2_integration.chat.id}"
}

resource "aws_apigatewayv2_route" "recommend" {
  api_id               = aws_apigatewayv2_api.api.id
  api_key_required     = false
  authorization_scopes = []
  authorization_type   = "NONE"
  request_models       = {}
  route_key            = "POST /recommend"
  target               = "integrations/${aws_apigatewayv2_integration.recommend.id}"
}

resource "aws_apigatewayv2_stage" "default" {
  api_id          = aws_apigatewayv2_api.api.id
  auto_deploy     = true
  name            = "$default"
  stage_variables = {}
  default_route_settings {
    data_trace_enabled       = false
    detailed_metrics_enabled = false
    throttling_burst_limit   = var.throttling_burst_limit
    throttling_rate_limit    = var.throttling_rate_limit
  }

  lifecycle {
    ignore_changes = [deployment_id]                       # Auto-deploy changes this by itself; never fight it
  }
}

# ===== Lambda: API permissions =====
resource "aws_lambda_permission" "chat_from_api" {
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.chatbot.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.api.execution_arn}/*/*/chat"
  statement_id  = var.chat_statement_id
}

resource "aws_lambda_permission" "recommend_from_api" {
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.recommend.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.api.execution_arn}/*/*/recommend"
  statement_id  = var.recommend_statement_id
}

# ===== Lambda: functions (settings only; CodeBuild owns the code) =====
resource "aws_lambda_function" "chatbot" {
  filename = "placeholder.zip"

  lifecycle {
    ignore_changes = [filename, source_code_hash, code_sha256]
  }

  architectures                  = ["x86_64"]
  function_name                  = local.chatbot_name
  handler                        = "lambda_function.lambda_handler"
  layers                         = []
  memory_size                    = 128
  package_type                   = "Zip"
  reserved_concurrent_executions = -1
  role                           = aws_iam_role.chatbot.arn
  runtime                        = "python3.15"
  skip_destroy                   = false
  timeout                        = var.chatbot_timeout
  environment {
    variables = {
      ALLOWED_ORIGIN = var.chatbot_allowed_origin
      MODEL_ID       = var.model_id
      PROFILES_TABLE = aws_dynamodb_table.profiles.name
    }
  }
  ephemeral_storage {
    size = 512
  }
  logging_config {
    log_format = "Text"
    log_group  = "/aws/lambda/${local.chatbot_name}"
  }
  tracing_config {
    mode = "PassThrough"
  }
}

resource "aws_lambda_function" "recommend" {
  filename = "placeholder.zip"

  lifecycle {
    ignore_changes = [filename, source_code_hash, code_sha256]
  }

  architectures                  = ["x86_64"]
  function_name                  = local.recommend_name
  handler                        = "lambda_function.lambda_handler"
  layers                         = ["arn:aws:lambda:us-east-1:${var.account_id}:layer:boto3-layer:1"]
  memory_size                    = 128
  package_type                   = "Zip"
  reserved_concurrent_executions = -1
  role                           = aws_iam_role.recommend.arn
  runtime                        = "python3.15"
  skip_destroy                   = false
  timeout                        = var.recommend_timeout
  environment {
    variables = {
      KNOWLEDGE_BASE_ID = var.knowledge_base_id
      MODEL_ID          = var.model_id
      PROFILES_TABLE    = aws_dynamodb_table.profiles.name
    }
  }
  ephemeral_storage {
    size = 512
  }
  logging_config {
    log_format = "Text"
    log_group  = "/aws/lambda/${local.recommend_name}"
  }
  tracing_config {
    mode = "PassThrough"
  }
}

# ===== IAM: roles =====
resource "aws_iam_role" "chatbot" {
  assume_role_policy = jsonencode({
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
    Version = "2012-10-17"
  })
  force_detach_policies = false
  max_session_duration  = 3600
  name                  = var.chatbot_role_name
  path                  = "/service-role/"
}

resource "aws_iam_role" "recommend" {
  assume_role_policy = jsonencode({
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
    Version = "2012-10-17"
  })
  force_detach_policies = false
  max_session_duration  = 3600
  name                  = var.recommend_role_name
  path                  = "/service-role/"
}

# ===== IAM: inline policies (one resource per map entry) =====
resource "aws_iam_role_policy" "chatbot" {
  for_each = var.chatbot_inline_policies                   # Repeat this block for every entry in the map
  name     = each.key                                      # The entry's name, e.g. "BedrockTableAccess"
  policy   = each.value                                    # The entry's JSON text
  role     = aws_iam_role.chatbot.name
}

resource "aws_iam_role_policy" "recommend" {
  for_each = var.recommend_inline_policies
  name     = each.key
  policy   = each.value
  role     = aws_iam_role.recommend.name
}

# ===== IAM: CloudWatch Logs policies (console-made) and attachments =====
resource "aws_iam_policy" "chatbot_logs" {
  name = var.chatbot_logs_policy_name
  path = "/service-role/"
  policy = jsonencode({
    Statement = [{
      Action   = "logs:CreateLogGroup"
      Effect   = "Allow"
      Resource = "arn:aws:logs:us-east-1:${var.account_id}:*"
      }, {
      Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
      Effect   = "Allow"
      Resource = ["arn:aws:logs:us-east-1:${var.account_id}:log-group:/aws/lambda/${local.chatbot_name}:*"]
    }]
    Version = "2012-10-17"
  })
}

resource "aws_iam_policy" "recommend_logs" {
  name = var.recommend_logs_policy_name
  path = "/service-role/"
  policy = jsonencode({
    Statement = [{
      Action   = "logs:CreateLogGroup"
      Effect   = "Allow"
      Resource = "arn:aws:logs:us-east-1:${var.account_id}:*"
      }, {
      Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
      Effect   = "Allow"
      Resource = ["arn:aws:logs:us-east-1:${var.account_id}:log-group:/aws/lambda/${local.recommend_name}:*"]
    }]
    Version = "2012-10-17"
  })
}

resource "aws_iam_role_policy_attachment" "chatbot_logs" {
  policy_arn = aws_iam_policy.chatbot_logs.arn
  role       = aws_iam_role.chatbot.name
}

resource "aws_iam_role_policy_attachment" "recommend_logs" {
  policy_arn = aws_iam_policy.recommend_logs.arn
  role       = aws_iam_role.recommend.name
}