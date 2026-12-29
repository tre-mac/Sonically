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
