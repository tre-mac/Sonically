# Staging = the shared template + staging's values.
module "env" {                                             # Use a module; its resources live under module.env.*
  source = "../modules/sonically-env"                      # The template folder, relative to this folder

  account_id  = var.account_id                             # Passed through from TF_VAR_account_id
  name_suffix = "-staging"

  # Website
  aliases               = ["sonically.dev"]
  oac_name              = "oac-sonically-web-design-staging.s3.us-east-1.amazon-my1nbghk7xk"
  origin_id             = "sonically-web-design-staging.s3.us-east-1.amazonaws.com-my1nb5cxz4r"
  web_acl_arn           = "arn:aws:wafv2:us-east-1:${var.account_id}:global/webacl/CreatedByCloudFront-787cb8f3/a38d423a-4de7-4b1e-a50c-e84a59988ec1"
  certificate_arn       = "arn:aws:acm:us-east-1:${var.account_id}:certificate/a09bd465-5487-4c97-8800-f299fd419544"
  password_function_arn = "arn:aws:cloudfront::${var.account_id}:function/staging-password"

  # API
  cors_allow_origins     = ["http://d3l86cxe2g4etf.cloudfront.net", "http://localhost:8000", "https://sonically.dev"]
  cors_max_age           = 30
  throttling_burst_limit = 0
  throttling_rate_limit  = 0
  chat_statement_id      = "0125d152-e697-5349-b5d3-36b7dc37620c"
  recommend_statement_id = "f455a464-1abc-5538-946c-839f24a641fa"

  # Lambda
  chatbot_timeout        = 3                               # Matches staging today (prod is 15); fix later in its own PR
  recommend_timeout      = 30
  chatbot_allowed_origin = "https://sonically.dev"
  model_id               = "us.anthropic.claude-haiku-4-5-20251001-v1:0"
  knowledge_base_id      = "FR9M6XTG5M"

  # IAM
  chatbot_role_name          = "lambdachatbotai-staging-role-d4qtqcso"
  recommend_role_name        = "lambdapromptai-staging-role-bgovg5d8"
  chatbot_logs_policy_name   = "AWSLambdaBasicExecutionRole-cd22ebee-ca85-4c74-9bf0-621a73bc6519"
  recommend_logs_policy_name = "AWSLambdaBasicExecutionRole-2b2618bf-3f61-40b2-9b66-2a66bc0300fd"

  chatbot_inline_policies = {
    BedrockTableAccess = jsonencode({
      Statement = [{
        Action   = ["dynamodb:GetItem", "dynamodb:PutItem"]
        Effect   = "Allow"
        Resource = "arn:aws:dynamodb:us-east-1:${var.account_id}:table/Profiles-staging"
        }, {
        Action   = "bedrock:InvokeModel"
        Effect   = "Allow"
        Resource = ["arn:aws:bedrock:us-east-1:${var.account_id}:inference-profile/us.anthropic.claude-haiku-4-5-20251001-v1:0", "arn:aws:bedrock:*::foundation-model/anthropic.claude-haiku-4-5-20251001-v1:0"]
      }]
      Version = "2012-10-17"
    })
  }

  recommend_inline_policies = {
    GetProfiles = jsonencode({
      Statement = [{
        Action   = "dynamodb:GetItem"
        Effect   = "Allow"
        Resource = "arn:aws:dynamodb:us-east-1:${var.account_id}:table/Profiles-staging"
        Sid      = "VisualEditor0"
      }]
      Version = "2012-10-17"
    })
    BedrockAccess = jsonencode({
      Statement = [{
        Action   = "bedrock:Retrieve"
        Effect   = "Allow"
        Resource = "arn:aws:bedrock:us-east-1:${var.account_id}:knowledge-base/FR9M6XTG5M"
        Sid      = "SearchKnowledgeBase"
        }, {
        Action   = "bedrock:InvokeModel"
        Effect   = "Allow"
        Resource = ["arn:aws:bedrock:us-east-1:${var.account_id}:inference-profile/us.anthropic.claude-haiku-4-5-20251001-v1:0", "arn:aws:bedrock:*::foundation-model/anthropic.claude-haiku-4-5-20251001-v1:0"]
        Sid      = "CallHaiku45"
      }]
      Version = "2012-10-17"
    })
  }
}

# ===== moved: same resources, new addresses inside the module (no changes in AWS) =====
moved {
  from = aws_dynamodb_table.profiles
  to   = module.env.aws_dynamodb_table.profiles
}
moved {
  from = aws_s3_bucket.site
  to   = module.env.aws_s3_bucket.site
}
moved {
  from = aws_s3_bucket_public_access_block.site
  to   = module.env.aws_s3_bucket_public_access_block.site
}
moved {
  from = aws_s3_bucket_policy.site
  to   = module.env.aws_s3_bucket_policy.site
}
moved {
  from = aws_cloudfront_origin_access_control.site
  to   = module.env.aws_cloudfront_origin_access_control.site
}
moved {
  from = aws_cloudfront_distribution.site
  to   = module.env.aws_cloudfront_distribution.site
}
moved {
  from = aws_apigatewayv2_api.api
  to   = module.env.aws_apigatewayv2_api.api
}
moved {
  from = aws_apigatewayv2_integration.chat
  to   = module.env.aws_apigatewayv2_integration.chat
}
moved {
  from = aws_apigatewayv2_integration.recommend
  to   = module.env.aws_apigatewayv2_integration.recommend
}
moved {
  from = aws_apigatewayv2_route.chat
  to   = module.env.aws_apigatewayv2_route.chat
}
moved {
  from = aws_apigatewayv2_route.recommend
  to   = module.env.aws_apigatewayv2_route.recommend
}
moved {
  from = aws_apigatewayv2_stage.default
  to   = module.env.aws_apigatewayv2_stage.default
}
moved {
  from = aws_lambda_permission.chat_from_api
  to   = module.env.aws_lambda_permission.chat_from_api
}
moved {
  from = aws_lambda_permission.recommend_from_api
  to   = module.env.aws_lambda_permission.recommend_from_api
}
moved {
  from = aws_lambda_function.chatbot
  to   = module.env.aws_lambda_function.chatbot
}
moved {
  from = aws_lambda_function.recommend
  to   = module.env.aws_lambda_function.recommend
}
moved {
  from = aws_iam_role.chatbot
  to   = module.env.aws_iam_role.chatbot
}
moved {
  from = aws_iam_role.recommend
  to   = module.env.aws_iam_role.recommend
}
moved {
  from = aws_iam_policy.chatbot_logs
  to   = module.env.aws_iam_policy.chatbot_logs
}
moved {
  from = aws_iam_policy.recommend_logs
  to   = module.env.aws_iam_policy.recommend_logs
}
moved {
  from = aws_iam_role_policy_attachment.chatbot_logs
  to   = module.env.aws_iam_role_policy_attachment.chatbot_logs
}
moved {
  from = aws_iam_role_policy_attachment.recommend_logs
  to   = module.env.aws_iam_role_policy_attachment.recommend_logs
}
moved {                                                    # Inline policies: old one-off names -> map entries
  from = aws_iam_role_policy.chatbot_bedrock_table
  to   = module.env.aws_iam_role_policy.chatbot["BedrockTableAccess"]
}
moved {
  from = aws_iam_role_policy.recommend_get_profiles
  to   = module.env.aws_iam_role_policy.recommend["GetProfiles"]
}
moved {
  from = aws_iam_role_policy.recommend_bedrock
  to   = module.env.aws_iam_role_policy.recommend["BedrockAccess"]
}