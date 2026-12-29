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
}