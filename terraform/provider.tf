provider "aws" {
    region = "us-east-1"
}
terraform {
    required_version = "~>1.7.4"
    required_providers {
     aws ={
        source = "hashicorp/aws"
     }   
    }

    backend "s3" {
        region = "us-east-1" # update region as required
        bucket = "backend-terraform-bucket-internal" # update with exiting S3 bucket to store backend
        key = "restore-opensearch-cluster-state-file/terraform.tfstate"  # update tf backend state file name as required
    }
}