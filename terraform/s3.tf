#create S3 bucket with AWS best practices
resource "aws_s3_bucket" "s3_bucket" {
  bucket = "<your-s3-bucket-name>"
  
  versioning {
    enabled = true
  }
  #enable encryption using sse kms


}