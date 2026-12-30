resource "aws_dynamodb_table" "profiles" {   
  name                        = "Profiles-staging"   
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
}# ===== Website: S3 =====

resource "aws_s3_bucket" "site" {          
  bucket = "sonically-web-design-staging"  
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
          "AWS:SourceArn" = "arn:aws:cloudfront::${var.account_id}:distribution/E3KFAJIYCKBH23"  
        }
      }
    }]
  })
}# __generated__ by Terraform
# Please review these resources and move them into your main configuration files.

# __generated__ by Terraform
resource "aws_cloudfront_origin_access_control" "site" {
  description                       = "Created by CloudFront"
  name                              = "oac-sonically-web-design-staging.s3.us-east-1.amazon-my1nbghk7xk"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# __generated__ by Terraform
resource "aws_cloudfront_distribution" "site" {
  aliases             = ["sonically.dev"]
  default_root_object = "index.html"
  enabled             = true
  http_version        = "http2"
  is_ipv6_enabled     = true
  price_class         = "PriceClass_All"
  retain_on_delete    = false
  staging             = false
  tags = {
    Name = "MBSR-staging"
  }
  wait_for_deployment = true
  web_acl_id          = "arn:aws:wafv2:us-east-1:555476105623:global/webacl/CreatedByCloudFront-787cb8f3/a38d423a-4de7-4b1e-a50c-e84a59988ec1"
  default_cache_behavior {
    allowed_methods        = ["GET", "HEAD"]
    cache_policy_id        = "658327ea-f89d-4fab-a63d-7e88639e58f6"
    cached_methods         = ["GET", "HEAD"]
    compress               = true
    default_ttl            = 0
    max_ttl                = 0
    min_ttl                = 0
    smooth_streaming       = false
    target_origin_id       = "sonically-web-design-staging.s3.us-east-1.amazonaws.com-my1nb5cxz4r"
    trusted_key_groups     = []
    trusted_signers        = []
    viewer_protocol_policy = "redirect-to-https"
    function_association {
      event_type   = "viewer-request"
      function_arn = "arn:aws:cloudfront::555476105623:function/staging-password"
    }
    grpc_config {
      enabled = false
    }
  }
  origin {
    connection_attempts         = 3
    connection_timeout          = 10
    domain_name                 = "sonically-web-design-staging.s3.us-east-1.amazonaws.com"
    origin_access_control_id    = "E3ESW5PQVB2IJG"
    origin_id                   = "sonically-web-design-staging.s3.us-east-1.amazonaws.com-my1nb5cxz4r"
    response_completion_timeout = 0
  }
  restrictions {
    geo_restriction {
      locations        = []
      restriction_type = "none"
    }
  }
  viewer_certificate {
    acm_certificate_arn            = "arn:aws:acm:us-east-1:555476105623:certificate/a09bd465-5487-4c97-8800-f299fd419544"
    cloudfront_default_certificate = false
    minimum_protocol_version       = "TLSv1.2_2025"
    ssl_support_method             = "sni-only"
  }
}
# __generated__ by Terraform
# Please review these resources and move them into your main configuration files.

# __generated__ by Terraform
resource "aws_apigatewayv2_api" "api" {
  api_key_selection_expression = "$request.header.x-api-key"
  disable_execute_api_endpoint = false
  ip_address_type              = "ipv4"
  name                         = "sonically-api-staging"
  protocol_type                = "HTTP"
  route_selection_expression   = "$request.method $request.path"
  cors_configuration {
    allow_credentials = false
    allow_headers     = ["content-type"]
    allow_methods     = ["OPTIONS", "POST"]
    allow_origins     = ["http://d3l86cxe2g4etf.cloudfront.net", "http://localhost:8000", "https://sonically.dev"]
    expose_headers    = []
    max_age           = 30
  }
}

# __generated__ by Terraform
resource "aws_apigatewayv2_route" "recommend" {
  api_id               = "cenzgft1i3"
  api_key_required     = false
  authorization_scopes = []
  authorization_type   = "NONE"
  request_models       = {}
  route_key            = "POST /recommend"
  target               = "integrations/w6tyras"
}

# __generated__ by Terraform
resource "aws_apigatewayv2_integration" "recommend" {
  api_id                 = "cenzgft1i3"
  connection_type        = "INTERNET"
  integration_method     = "POST"
  integration_type       = "AWS_PROXY"
  integration_uri        = "arn:aws:lambda:us-east-1:${var.account_id}:function:lambdapromptai-staging"
  payload_format_version = "2.0"
  request_parameters     = {}
  request_templates      = {}
  timeout_milliseconds   = 30000
}

# __generated__ by Terraform
resource "aws_apigatewayv2_integration" "chat" {
  api_id                 = "cenzgft1i3"
  connection_type        = "INTERNET"
  integration_method     = "POST"
  integration_type       = "AWS_PROXY"
  integration_uri        = "arn:aws:lambda:us-east-1:${var.account_id}:function:lambdachatbotai-staging"
  payload_format_version = "2.0"
  request_parameters     = {}
  request_templates      = {}
  timeout_milliseconds   = 30000
}

# __generated__ by Terraform
resource "aws_apigatewayv2_route" "chat" {
  api_id               = "cenzgft1i3"
  api_key_required     = false
  authorization_scopes = []
  authorization_type   = "NONE"
  request_models       = {}
  route_key            = "POST /chat"
  target               = "integrations/4brg2v8"
}

# __generated__ by Terraform
resource "aws_apigatewayv2_stage" "default" {
  api_id          = "cenzgft1i3"
  auto_deploy     = true
  deployment_id   = "al55xp"
  name            = "$default"
  stage_variables = {}
  default_route_settings {
    data_trace_enabled       = false
    detailed_metrics_enabled = false
    throttling_burst_limit   = 0
    throttling_rate_limit    = 0
  }
}
# __generated__ by Terraform
# Please review these resources and move them into your main configuration files.

# __generated__ by Terraform
resource "aws_lambda_permission" "recommend_from_api" {
  action        = "lambda:InvokeFunction"
  function_name = "lambdapromptai-staging"
  principal     = "apigateway.amazonaws.com"
  source_arn    = "arn:aws:execute-api:us-east-1:${var.account_id}:cenzgft1i3/*/*/recommend"
  statement_id  = "f455a464-1abc-5538-946c-839f24a641fa"
}

# __generated__ by Terraform
resource "aws_lambda_permission" "chat_from_api" {
  action        = "lambda:InvokeFunction"
  function_name = "lambdachatbotai-staging"
  principal     = "apigateway.amazonaws.com"
  source_arn    = "arn:aws:execute-api:us-east-1:${var.account_id}:cenzgft1i3/*/*/chat"
  statement_id  = "0125d152-e697-5349-b5d3-36b7dc37620c"
}

# __generated__ by Terraform
resource "aws_lambda_function" "recommend" {
  filename = "placeholder.zip"

  lifecycle {
    ignore_changes = [filename, source_code_hash]
  }

  architectures                  = ["x86_64"]
  code_sha256                    = "TSI6sUMwclBCDJcNV7OQr14nSSw6zg5pDhHUTZcI79A="
  function_name                  = "lambdapromptai-staging"
  handler                        = "lambda_function.lambda_handler"
  layers                         = ["arn:aws:lambda:us-east-1:${var.account_id}:layer:boto3-layer:1"]
  memory_size                    = 128
  package_type                   = "Zip"
  reserved_concurrent_executions = -1
  role                           = "arn:aws:iam::${var.account_id}:role/service-role/lambdapromptai-staging-role-bgovg5d8"
  runtime                        = "python3.15"
  skip_destroy                   = false
  timeout                        = 30
  environment {
    variables = {
      KNOWLEDGE_BASE_ID = "FR9M6XTG5M"
      MODEL_ID          = "us.anthropic.claude-haiku-4-5-20251001-v1:0"
      PROFILE_TABLE     = "Profiles-staging"
    }
  }
  ephemeral_storage {
    size = 512
  }
  logging_config {
    log_format = "Text"
    log_group  = "/aws/lambda/lambdapromptai-staging"
  }
  tracing_config {
    mode = "PassThrough"
  }
}

# __generated__ by Terraform
resource "aws_lambda_function" "chatbot" {
  filename = "placeholder.zip"

  lifecycle {
    ignore_changes = [filename, source_code_hash]
  }

  architectures                  = ["x86_64"]
  code_sha256                    = "Q7EJszRpOZFKFrysWk/3HlMVDiLC9I6uivtkeCsHakA="
  function_name                  = "lambdachatbotai-staging"
  handler                        = "lambda_function.lambda_handler"
  layers                         = []
  memory_size                    = 128
  package_type                   = "Zip"
  reserved_concurrent_executions = -1
  role                           = "arn:aws:iam::${var.account_id}:role/service-role/lambdachatbotai-staging-role-d4qtqcso"
  runtime                        = "python3.15"
  skip_destroy                   = false
  timeout                        = 3
  environment {
    variables = {
      ALLOWED_ORIGIN = "https://sonically.dev"
      MODEL_ID       = "us.anthropic.claude-haiku-4-5-20251001-v1:0"
      PROFILES_TABLE = "Profiles-staging"
    }
  }
  ephemeral_storage {
    size = 512
  }
  logging_config {
    log_format = "Text"
    log_group  = "/aws/lambda/lambdachatbotai-staging"
  }
  tracing_config {
    mode = "PassThrough"
  }
}
