# __generated__ by Terraform
# Please review these resources and move them into your main configuration files.

# __generated__ by Terraform
resource "aws_s3_bucket_public_access_block" "site" {
  block_public_acls       = true
  block_public_policy     = true
  bucket                  = "sonically-web-design"
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# __generated__ by Terraform
resource "aws_s3_bucket_policy" "site" {
  bucket = "sonically-web-design"
  policy = jsonencode({
    Id = "PolicyForCloudFrontPrivateContent"
    Statement = [{
      Action = "s3:GetObject"
      Condition = {
        ArnLike = {
          "AWS:SourceArn" = aws_cloudfront_distribution.site.arn
        }
      }
      Effect = "Allow"
      Principal = {
        Service = "cloudfront.amazonaws.com"
      }
      Resource = "arn:aws:s3:::sonically-web-design/*"
      Sid      = "AllowCloudFrontServicePrincipal"
    }]
    Version = "2008-10-17"
  })
}

# __generated__ by Terraform
resource "aws_dynamodb_table" "profiles" {
  billing_mode                = "PAY_PER_REQUEST"
  deletion_protection_enabled = false
  hash_key                    = "userId"
  name                        = "Profiles"
  read_capacity               = 0
  stream_enabled              = false
  table_class                 = "STANDARD"
  write_capacity              = 0
  attribute {
    name = "userId"
    type = "S"
  }
  point_in_time_recovery {
    enabled = false
  }
  ttl {
    enabled = false
  }
}

# __generated__ by Terraform
resource "aws_cloudfront_origin_access_control" "site" {
  description                       = "Created by CloudFront"
  name                              = "oac-sonically-web-design.s3.us-east-1.amazonaws.com-mw5ptp46lph"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# __generated__ by Terraform
resource "aws_cloudfront_distribution" "site" {
  aliases             = ["sonically.net", "www.sonically.net"]
  default_root_object = "index.html"
  enabled             = true
  http_version        = "http2"
  is_ipv6_enabled     = true
  price_class         = "PriceClass_All"
  retain_on_delete    = false
  staging             = false
  tags = {
    Name = "MBSR"
  }
  wait_for_deployment = true
  web_acl_id          = "arn:aws:wafv2:us-east-1:${var.account_id}:global/webacl/CreatedByCloudFront-33b9a127/2068f584-d326-4395-9e56-b605f4240b60"
  default_cache_behavior {
    allowed_methods        = ["GET", "HEAD"]
    cache_policy_id        = "658327ea-f89d-4fab-a63d-7e88639e58f6"
    cached_methods         = ["GET", "HEAD"]
    compress               = true
    default_ttl            = 0
    max_ttl                = 0
    min_ttl                = 0
    smooth_streaming       = false
    target_origin_id       = "sonically-web-design.s3.us-east-1.amazonaws.com-mw5pte1tp8s"
    trusted_key_groups     = []
    trusted_signers        = []
    viewer_protocol_policy = "redirect-to-https"
    grpc_config {
      enabled = false
    }
  }
  origin {
    connection_attempts         = 3
    connection_timeout          = 10
    domain_name                 = "sonically-web-design.s3.us-east-1.amazonaws.com"
    origin_access_control_id    = aws_cloudfront_origin_access_control.site.id
    origin_id                   = "sonically-web-design.s3.us-east-1.amazonaws.com-mw5pte1tp8s"
    response_completion_timeout = 0
  }
  restrictions {
    geo_restriction {
      locations        = []
      restriction_type = "none"
    }
  }
  viewer_certificate {
    acm_certificate_arn            = "arn:aws:acm:us-east-1:${var.account_id}:certificate/93c52f9a-be02-46cc-9142-79089e47b47b"
    cloudfront_default_certificate = false
    minimum_protocol_version       = "TLSv1.2_2025"
    ssl_support_method             = "sni-only"
  }
}

# __generated__ by Terraform
resource "aws_s3_bucket" "site" {
  bucket              = "sonically-web-design"
  bucket_namespace    = "global"
  force_destroy       = false
  object_lock_enabled = false
}
# __generated__ by Terraform
# Please review these resources and move them into your main configuration files.

# __generated__ by Terraform
resource "aws_apigatewayv2_api" "api" {
  api_key_selection_expression = "$request.header.x-api-key"
  disable_execute_api_endpoint = false
  ip_address_type              = "ipv4"
  name                         = "sonically-api"
  protocol_type                = "HTTP"
  route_selection_expression   = "$request.method $request.path"
  cors_configuration {
    allow_credentials = false
    allow_headers     = ["content-type"]
    allow_methods     = ["OPTIONS", "POST"]
    allow_origins     = ["http://localhost:8000", "https://d3g8axe8fn9xir.cloudfront.net", "https://sonically.dev", "https://sonically.net", "https://www.sonically.net"]
    expose_headers    = []
    max_age           = 300
  }
}

# __generated__ by Terraform
resource "aws_apigatewayv2_route" "recommend" {
  api_id               = aws_apigatewayv2_api.api.id
  api_key_required     = false
  authorization_scopes = []
  authorization_type   = "NONE"
  request_models       = {}
  route_key            = "POST /recommend"
  target               = "integrations/${aws_apigatewayv2_integration.recommend.id}"
}

# __generated__ by Terraform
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

# __generated__ by Terraform
resource "aws_apigatewayv2_route" "chat" {
  api_id               = aws_apigatewayv2_api.api.id
  api_key_required     = false
  authorization_scopes = []
  authorization_type   = "NONE"
  request_models       = {}
  route_key            = "POST /chat"
  target               = "integrations/${aws_apigatewayv2_integration.chat.id}"
}

# __generated__ by Terraform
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

# __generated__ by Terraform
resource "aws_apigatewayv2_stage" "default" {
  api_id          = aws_apigatewayv2_api.api.id
  auto_deploy     = true
  deployment_id   = "eitagi"
  name            = "$default"
  stage_variables = {}
  default_route_settings {
    data_trace_enabled       = false
    detailed_metrics_enabled = false
    throttling_burst_limit   = 10
    throttling_rate_limit    = 5
  }
}
# __generated__ by Terraform
# Please review these resources and move them into your main configuration files.

# __generated__ by Terraform
resource "aws_lambda_permission" "recommend_from_api" {
  action        = "lambda:InvokeFunction"
  function_name = "lambdapromptai"
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.api.execution_arn}/*/*/recommend"
  statement_id  = "294c2ccf-7cb8-505b-8ff2-0de1c92fad23"
}

# __generated__ by Terraform
resource "aws_lambda_permission" "chat_from_api" {
  action        = "lambda:InvokeFunction"
  function_name = "lambdachatbotai"
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.api.execution_arn}/*/*/chat"
  statement_id  = "e3ebcc58-754c-5862-9d91-d06648b30771"
}

# __generated__ by Terraform
resource "aws_lambda_function" "chatbot" {
  filename = "placeholder.zip"

  lifecycle {
    ignore_changes = [filename, source_code_hash, code_sha256]
  }

  architectures                  = ["x86_64"]
  function_name                  = "lambdachatbotai"
  handler                        = "lambda_function.lambda_handler"
  layers                         = []
  memory_size                    = 128
  package_type                   = "Zip"
  reserved_concurrent_executions = -1
  role                           = aws_iam_role.chatbot.arn
  runtime                        = "python3.15"
  skip_destroy                   = false
  timeout                        = 15
  environment {
    variables = {
      ALLOWED_ORIGIN = "https://www.sonically.net"
      MODEL_ID       = "us.anthropic.claude-haiku-4-5-20251001-v1:0"
      PROFILES_TABLE = "Profiles"
    }
  }
  ephemeral_storage {
    size = 512
  }
  logging_config {
    log_format = "Text"
    log_group  = "/aws/lambda/lambdachatbotai"
  }
  tracing_config {
    mode = "PassThrough"
  }
}

# __generated__ by Terraform
resource "aws_lambda_function" "recommend" {
  filename = "placeholder.zip"

  lifecycle {
    ignore_changes = [filename, source_code_hash, code_sha256]
  }

  architectures                  = ["x86_64"]
  function_name                  = "lambdapromptai"
  handler                        = "lambda_function.lambda_handler"
  layers                         = ["arn:aws:lambda:us-east-1:${var.account_id}:layer:boto3-layer:1"]
  memory_size                    = 128
  package_type                   = "Zip"
  reserved_concurrent_executions = -1
  role                           = aws_iam_role.recommend.arn
  runtime                        = "python3.15"
  skip_destroy                   = false
  timeout                        = 30
  environment {
    variables = {
      KNOWLEDGE_BASE_ID = "FR9M6XTG5M"
      MODEL_ID          = "us.anthropic.claude-haiku-4-5-20251001-v1:0"
      PROFILES_TABLE    = "Profiles"
    }
  }
  ephemeral_storage {
    size = 512
  }
  logging_config {
    log_format = "Text"
    log_group  = "/aws/lambda/lambdapromptai"
  }
  tracing_config {
    mode = "PassThrough"
  }
}
# __generated__ by Terraform
# Please review these resources and move them into your main configuration files.

# __generated__ by Terraform
resource "aws_iam_role_policy_attachment" "chatbot_logs" {
  policy_arn = aws_iam_policy.chatbot_logs.arn
  role       = aws_iam_role.chatbot.name
}

# __generated__ by Terraform
resource "aws_iam_role_policy" "recommend_get_profiles" {
  name = "GetUserProfile"
  policy = jsonencode({
    Statement = [{
      Action   = "dynamodb:GetItem"
      Effect   = "Allow"
      Resource = "arn:aws:dynamodb:us-east-1:555476105623:table/Profiles"
      Sid      = "VisualEditor0"
    }]
    Version = "2012-10-17"
  })
  role = aws_iam_role.recommend.name
}

# __generated__ by Terraform
resource "aws_iam_role_policy_attachment" "recommend_logs" {
  policy_arn = aws_iam_policy.recommend_logs.arn
  role       = aws_iam_role.recommend.name
}

# __generated__ by Terraform
resource "aws_iam_policy" "chatbot_logs" {
  name = "AWSLambdaBasicExecutionRole-6595eee0-52c1-46dc-bc70-d1cddf49d138"
  path = "/service-role/"
  policy = jsonencode({
    Statement = [{
      Action   = "logs:CreateLogGroup"
      Effect   = "Allow"
      Resource = "arn:aws:logs:us-east-1:555476105623:*"
      }, {
      Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
      Effect   = "Allow"
      Resource = ["arn:aws:logs:us-east-1:555476105623:log-group:/aws/lambda/lambdachatbotai:*"]
    }]
    Version = "2012-10-17"
  })
}

# __generated__ by Terraform
resource "aws_iam_role_policy" "recommend_bedrock" {
  name = "BedrockPerm"
  policy = jsonencode({
    Statement = [{
      Action   = "bedrock-mantle:CreateInference"
      Effect   = "Allow"
      Resource = "*"
    }]
    Version = "2012-10-17"
  })
  role = aws_iam_role.recommend.name
}

# __generated__ by Terraform
resource "aws_iam_policy" "recommend_logs" {
  name = "AWSLambdaBasicExecutionRole-1df0cee4-307d-40ec-94a9-2a990aab64e3"
  path = "/service-role/"
  policy = jsonencode({
    Statement = [{
      Action   = "logs:CreateLogGroup"
      Effect   = "Allow"
      Resource = "arn:aws:logs:us-east-1:555476105623:*"
      }, {
      Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
      Effect   = "Allow"
      Resource = ["arn:aws:logs:us-east-1:555476105623:log-group:/aws/lambda/lambdapromptai:*"]
    }]
    Version = "2012-10-17"
  })
}

# __generated__ by Terraform
resource "aws_iam_role_policy" "recommend_kb_read" {
  name = "KBaseRead"
  policy = jsonencode({
    Statement = [{
      Action   = "bedrock:Retrieve"
      Effect   = "Allow"
      Resource = "arn:aws:bedrock:us-east-1:555476105623:knowledge-base/FR9M6XTG5M"
      Sid      = "SearchKnowledgeBase"
      }, {
      Action   = "bedrock:InvokeModel"
      Effect   = "Allow"
      Resource = ["arn:aws:bedrock:us-east-1:555476105623:inference-profile/us.anthropic.claude-haiku-4-5-20251001-v1:0", "arn:aws:bedrock:*::foundation-model/anthropic.claude-haiku-4-5-20251001-v1:0"]
      Sid      = "CallHaiku45"
    }]
    Version = "2012-10-17"
  })
  role = aws_iam_role.recommend.name
}

# __generated__ by Terraform
resource "aws_iam_role_policy" "chatbot_access" {
  name = "chatbot-access"
  policy = jsonencode({
    Statement = [{
      Action   = ["dynamodb:GetItem", "dynamodb:PutItem"]
      Effect   = "Allow"
      Resource = "arn:aws:dynamodb:us-east-1:555476105623:table/Profiles"
      }, {
      Action   = "bedrock:InvokeModel"
      Effect   = "Allow"
      Resource = ["arn:aws:bedrock:us-east-1:555476105623:inference-profile/us.anthropic.claude-haiku-4-5-20251001-v1:0", "arn:aws:bedrock:*::foundation-model/anthropic.claude-haiku-4-5-20251001-v1:0"]
    }]
    Version = "2012-10-17"
  })
  role = aws_iam_role.chatbot.name
}

# __generated__ by Terraform
resource "aws_iam_role" "recommend" {
  assume_role_policy = jsonencode({
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "lambda.amazonaws.com"
      }
    }]
    Version = "2012-10-17"
  })
  force_detach_policies = false
  max_session_duration  = 3600
  name                  = "lambdapromptai-role-c6ka64ku"
  path                  = "/service-role/"
  inline_policy {
    name = "BedrockPerm"
    policy = jsonencode({
      Statement = [{
        Action   = "bedrock-mantle:CreateInference"
        Effect   = "Allow"
        Resource = "*"
      }]
      Version = "2012-10-17"
    })
  }
  inline_policy {
    name = "GetUserProfile"
    policy = jsonencode({
      Statement = [{
        Action   = "dynamodb:GetItem"
        Effect   = "Allow"
        Resource = "arn:aws:dynamodb:us-east-1:555476105623:table/Profiles"
        Sid      = "VisualEditor0"
      }]
      Version = "2012-10-17"
    })
  }
  inline_policy {
    name = "KBaseRead"
    policy = jsonencode({
      Statement = [{
        Action   = "bedrock:Retrieve"
        Effect   = "Allow"
        Resource = "arn:aws:bedrock:us-east-1:555476105623:knowledge-base/FR9M6XTG5M"
        Sid      = "SearchKnowledgeBase"
        }, {
        Action   = "bedrock:InvokeModel"
        Effect   = "Allow"
        Resource = ["arn:aws:bedrock:us-east-1:555476105623:inference-profile/us.anthropic.claude-haiku-4-5-20251001-v1:0", "arn:aws:bedrock:*::foundation-model/anthropic.claude-haiku-4-5-20251001-v1:0"]
        Sid      = "CallHaiku45"
      }]
      Version = "2012-10-17"
    })
  }
}

# __generated__ by Terraform
resource "aws_iam_role" "chatbot" {
  assume_role_policy = jsonencode({
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "lambda.amazonaws.com"
      }
    }]
    Version = "2012-10-17"
  })
  force_detach_policies = false
  max_session_duration  = 3600
  name                  = "lambdachatbotai-role-mk5g00hl"
  path                  = "/service-role/"
  inline_policy {
    name = "chatbot-access"
    policy = jsonencode({
      Statement = [{
        Action   = ["dynamodb:GetItem", "dynamodb:PutItem"]
        Effect   = "Allow"
        Resource = "arn:aws:dynamodb:us-east-1:555476105623:table/Profiles"
        }, {
        Action   = "bedrock:InvokeModel"
        Effect   = "Allow"
        Resource = ["arn:aws:bedrock:us-east-1:555476105623:inference-profile/us.anthropic.claude-haiku-4-5-20251001-v1:0", "arn:aws:bedrock:*::foundation-model/anthropic.claude-haiku-4-5-20251001-v1:0"]
      }]
      Version = "2012-10-17"
    })
  }
}
