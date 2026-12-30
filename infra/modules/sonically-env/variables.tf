# Inputs for one Sonically environment. Each environment folder (staging, prod)
# passes its own values; the resources in main.tf read them as var.<name>.

variable "account_id" {
  type        = string
  description = "AWS account ID (passed from the environment's TF_VAR_account_id)"
}

variable "name_suffix" {
  type        = string
  description = "Added to resource names: \"-staging\" for staging, \"\" for prod"
}

# ----- Website: CloudFront -----
variable "aliases" {
  type        = list(string)                 # A list of text values
  description = "Custom domains served by the distribution"
}

variable "oac_name" {
  type        = string
  description = "Origin Access Control name (has a random suffix from the console)"
}

variable "origin_id" {
  type        = string
  description = "CloudFront origin ID for the bucket (random suffix from the console)"
}

variable "web_acl_arn" {
  type        = string
  description = "WAF web ACL attached to the distribution"
}

variable "certificate_arn" {
  type        = string
  description = "ACM certificate for the custom domains"
}

variable "password_function_arn" {
  type        = string
  default     = ""                           # Empty = no password function (prod)
  description = "CloudFront Function that password-protects the site; empty for none"
}

# ----- API Gateway -----
variable "cors_allow_origins" {
  type        = list(string)
  description = "Websites allowed to call the API from a browser"
}

variable "cors_max_age" {
  type        = number                       # A number, no quotes
  description = "Seconds a browser may cache the CORS answer"
}

variable "throttling_burst_limit" {
  type        = number
  description = "Max requests in a burst on the default route"
}

variable "throttling_rate_limit" {
  type        = number
  description = "Steady requests per second on the default route"
}

variable "chat_statement_id" {
  type        = string
  description = "Statement ID of the permission letting the API call the chatbot"
}

variable "recommend_statement_id" {
  type        = string
  description = "Statement ID of the permission letting the API call the PromptAI"
}

# ----- Lambda -----
variable "chatbot_timeout" {
  type        = number
  description = "Chatbot Lambda timeout in seconds"
}

variable "recommend_timeout" {
  type        = number
  description = "PromptAI Lambda timeout in seconds"
}

variable "chatbot_allowed_origin" {
  type        = string
  description = "ALLOWED_ORIGIN env var of the chatbot (the site's main address)"
}

variable "model_id" {
  type        = string
  description = "Bedrock model / inference profile both Lambdas call"
}

variable "knowledge_base_id" {
  type        = string
  description = "Bedrock Knowledge Base the PromptAI searches"
}

# ----- IAM -----
variable "chatbot_role_name" {
  type        = string
  description = "IAM role name of the chatbot Lambda (random suffix from the console)"
}

variable "recommend_role_name" {
  type        = string
  description = "IAM role name of the PromptAI Lambda"
}

variable "chatbot_logs_policy_name" {
  type        = string
  description = "Name of the console-made CloudWatch Logs policy for the chatbot"
}

variable "recommend_logs_policy_name" {
  type        = string
  description = "Name of the console-made CloudWatch Logs policy for the PromptAI"
}

variable "chatbot_inline_policies" {
  type        = map(string)                  # A map: policy name => policy JSON text
  description = "Inline policies on the chatbot role, keyed by policy name"
}

variable "recommend_inline_policies" {
  type        = map(string)
  description = "Inline policies on the PromptAI role, keyed by policy name"
}