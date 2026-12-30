# Production = the shared template + production's values.
module "env" {
  source = "../modules/sonically-env"

  account_id  = var.account_id
  name_suffix = ""

  aliases         = ["sonically.net", "www.sonically.net"]
  oac_name        = "oac-sonically-web-design.s3.us-east-1.amazonaws.com-mw5ptp46lph"
  origin_id       = "sonically-web-design.s3.us-east-1.amazonaws.com-mw5pte1tp8s"
  web_acl_arn     = "arn:aws:wafv2:us-east-1:${var.account_id}:global/webacl/CreatedByCloudFront-33b9a127/2068f584-d326-4395-9e56-b605f4240b60"
  certificate_arn = "arn:aws:acm:us-east-1:${var.account_id}:certificate/93c52f9a-be02-46cc-9142-79089e47b47b"

  cors_allow_origins     = ["http://localhost:8000", "https://d3g8axe8fn9xir.cloudfront.net", "https://sonically.dev", "https://sonically.net", "https://www.sonically.net"]
  cors_max_age           = 300
  throttling_burst_limit = 10
  throttling_rate_limit  = 5
  chat_statement_id      = "e3ebcc58-754c-5862-9d91-d06648b30771"
  recommend_statement_id = "294c2ccf-7cb8-505b-8ff2-0de1c92fad23"

  chatbot_timeout        = 15
  recommend_timeout      = 30
  chatbot_allowed_origin = "https://www.sonically.net"
  model_id               = "us.anthropic.claude-haiku-4-5-20251001-v1:0"
  knowledge_base_id      = "FR9M6XTG5M"

  chatbot_role_name          = "lambdachatbotai-role-mk5g00hl"
  recommend_role_name        = "lambdapromptai-role-c6ka64ku"
  chatbot_logs_policy_name   = "AWSLambdaBasicExecutionRole-6595eee0-52c1-46dc-bc70-d1cddf49d138"
  recommend_logs_policy_name = "AWSLambdaBasicExecutionRole-1df0cee4-307d-40ec-94a9-2a990aab64e3"

  chatbot_inline_policies = {
    "chatbot-access" = jsonencode({
      Statement = [{
        Action   = ["dynamodb:GetItem", "dynamodb:PutItem"]
        Effect   = "Allow"
        Resource = "arn:aws:dynamodb:us-east-1:${var.account_id}:table/Profiles"
        }, {
        Action   = "bedrock:InvokeModel"
        Effect   = "Allow"
        Resource = ["arn:aws:bedrock:us-east-1:${var.account_id}:inference-profile/us.anthropic.claude-haiku-4-5-20251001-v1:0", "arn:aws:bedrock:*::foundation-model/anthropic.claude-haiku-4-5-20251001-v1:0"]
      }]
      Version = "2012-10-17"
    })
  }

  recommend_inline_policies = {
    BedrockPerm = jsonencode({
      Statement = [{
        Action   = "bedrock-mantle:CreateInference"
        Effect   = "Allow"
        Resource = "*"
      }]
      Version = "2012-10-17"
    })
    GetUserProfile = jsonencode({
      Statement = [{
        Action   = "dynamodb:GetItem"
        Effect   = "Allow"
        Resource = "arn:aws:dynamodb:us-east-1:${var.account_id}:table/Profiles"
        Sid      = "VisualEditor0"
      }]
      Version = "2012-10-17"
    })
    KBaseRead = jsonencode({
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
moved {
  from = aws_iam_role_policy.chatbot_access
  to   = module.env.aws_iam_role_policy.chatbot["chatbot-access"]
}
moved {
  from = aws_iam_role_policy.recommend_bedrock
  to   = module.env.aws_iam_role_policy.recommend["BedrockPerm"]
}
moved {
  from = aws_iam_role_policy.recommend_get_profiles
  to   = module.env.aws_iam_role_policy.recommend["GetUserProfile"]
}
moved {
  from = aws_iam_role_policy.recommend_kb_read
  to   = module.env.aws_iam_role_policy.recommend["KBaseRead"]
}
