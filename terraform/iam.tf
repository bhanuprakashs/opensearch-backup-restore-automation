resource "aws_iam_role" "opensearch_master_user_role" {
  name = "opensearch-master-user-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action    = "sts:AssumeRole"
        Effect    = "Allow"
        Principal = {
          AWS = "arn:aws:iam::${local.aws_account_id}:root"
        }
        Condition = {
          ArnLike = {
            "aws:PrincipalArn" = "${aws_iam_role.glue_job_role.arn}"
          }
        }
      }
    ]
  })
}
#create iam policy document for opensearch master user role with permisisons on S3 bucket and pass role on snapshot role
resource "aws_iam_policy" "opensearch_master_user_policy" {
  name = "opensearch-master-user-policy"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      
      {
        Action = [
          "cloudwatch:PutMetricData"
        ]
        Effect   = "Allow"
        Resource = "*"
      },

      {
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents",
          "logs:DescribeLogStreams",

        ]
        Effect   = "Allow"
        Resource = "*"
      },

      {
        Action = [
          "s3:DeleteObject",
          "s3:GetObject",
          "s3:GetObjectAcl",
          "s3:PutObject",
          "s3:PutObjectAcl",
          "s3:ListBucket",
          "s3:AbortMultipartUpload",
          "s3:ListMultipartUploadParts",
          "s3:ListBucketMultipartUploads",
          "s3:GetBucketLocation",
          "s3:ListBucketVersions"
        ]
        Effect   = "Allow"
        Resource = ["${aws_s3_bucket.s3_bucket.arn}",
          "${aws_s3_bucket.s3_bucket.arn}/*"
        ]
      },

      {
        Action = [
          "iam:PassRole"
        ]
        Effect   = "Allow"
        Resource = [
        aws_iam_role.glue_job_role.arn, 
        aws_iam_role.opensearch_master_user_role.arn,
        aws_iam_role.opensearch_snapshot_role.arn]
      }
    ]
  })
}

#create IAM role for glue job with permission on opensearch
resource "aws_iam_role" "glue_job_role" {
  name = "glue-job-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action    = "sts:AssumeRole"
        Effect    = "Allow"
        Principal = {
          Service = "glue.amazonaws.com"
        }
      }
    ]
  })
}
#create IAM policy for glue job with permission on opensearch
resource "aws_iam_policy" "glue_job_policy" {
  name = "glue-job-policy"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = [
          "cloudwatch:PutMetricData"
        ]
        Effect   = "Allow"
        Resource = "*"
      },

      {
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents",
          "logs:DescribeLogStreams",

        ]
        Effect   = "Allow"
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "s3:DeleteObject",
          "s3:GetObject",
          "s3:GetObjectAcl",
          "s3:PutObject",
          "s3:PutObjectAcl",
          "s3:ListBucket",
          "s3:AbortMultipartUpload",
          "s3:ListMultipartUploadParts",
          "s3:ListBucketMultipartUploads",
          "s3:GetBucketLocation",
          "s3:ListBucketVersions",
        ]
        Resource = ["${aws_s3_bucket.s3_bucket.arn}",
          "${aws_s3_bucket.s3_bucket.arn}/*"]
      },
      {
        Effect = "Allow"
        Action = [
          "glue:*",
          
        ]
        Resource = ["*"]
        
      },
      {
        Effect = "Allow"
        Action = [
          "ec2:Describe*",
          "ec2:*NetworkInterface*",
          "ec2:CreateNetworkInterface",
          "ec2:DeleteNetworkInterface",
          "ec2:DescribeNetworkInterfaces",
          "ec2:AttachNetworkInterface",
          "ec2:*"
          
        ]
        Resource = ["*"]
        
      },
      {
        Effect = "Allow"
        Action = [
          "sts:AssumeRole"
        ]
        Resource = [
          aws_iam_role.opensearch_master_user_role.arn,
          aws_iam_role.opensearch_snapshot_role.arn

        ]
      },
      {
        Effect = "Allow"
        Action = [
          "iam:PassRole"
        ]
        Resource = [
          aws_iam_role.glue_job_role.arn,
          aws_iam_role.opensearch_master_user_role.arn,
          aws_iam_role.opensearch_snapshot_role.arn

        ]
      },
      {
        Effect = "Allow"
        Action = [
          "es:ESHttp*",
          "es:Describe*"
        ]
        Resource = [
          "arn:aws:es:${data.aws_region.current.name}:${local.aws_account_id}:domain/${var.name_prefix}*"
        ]
      }
    ]
  })
}

#attach glue job policy to glue job role
resource "aws_iam_role_policy_attachment" "glue_job_policy_attachment" {
  role       = aws_iam_role.glue_job_role.name
  policy_arn = aws_iam_policy.glue_job_policy.arn
}
#create opensearch snapshot role
resource "aws_iam_role" "opensearch_snapshot_role" {
  name = "opensearch-snapshot-role"
  assume_role_policy = data.aws_iam_policy_document.opensearch_snapshot_role_assume_role_policy.json
}

#create assume role policy document for opensearch snapshot role
data "aws_iam_policy_document" "opensearch_snapshot_role_assume_role_policy" {
  statement {
    actions = ["sts:AssumeRole"]
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["opensearchservice.amazonaws.com"]
    }
    #add principals with opensearch
    principals {
      type        = "Service"
      identifiers = ["opensearchservice.amazonaws.com"]
    }
    condition {
      test = "StringEquals"
      variable = "aws:SourceAccount"
      values = [
        "${local.aws_account_id}"
      ]
    }
    condition {
      test = "ArnLike"
      variable = "aws:SourceArn"
      values = [
        "arn:aws:es:${data.aws_region.current.name}:${local.aws_account_id}:domain/${var.name_prefix}*"
      ]
    }   
  }
}

#create iam policy document with permissions on S3, opensearch, and passrole on snapshot role
data "aws_iam_policy_document" "opensearch_snapshot_policy" {
  
  statement {
    effect = "Allow"
    actions = [

      "s3:DeleteObject",
      "s3:GetObject",
      "s3:GetObjectAcl",
      "s3:PutObject",
      "s3:PutObjectAcl",
      "s3:GetBucketLocation",
      "s3:ListBucketMultipartUploads",
      "s3:ListBucketVersions",
      "s3:ListBucket",
      "s3:AbortMultipartUpload",
      "s3:ListMultipartUploadParts"

    ]
    resources = ["${aws_s3_bucket.s3_bucket.arn}",
          "${aws_s3_bucket.s3_bucket.arn}/*"]
  
  }
  statement {
    actions = [
      "cloudwatch:PutMetricData"
    ]
    effect   = "Allow"
    resources = ["*"]
  }

  statement {
    actions = [
      "logs:CreateLogGroup",
      "logs:CreateLogStream",
      "logs:PutLogEvents",
      "logs:DescribeLogStreams",
    ]
    effect   = "Allow"
    resources = ["*"]
  }
  statement {
    effect = "Allow"
    actions = [
      "es:ESHttp*",
      "es:Describe*"
    ]
    resources = [
      "arn:aws:es:${data.aws_region.current.name}:${local.aws_account_id}:domain/${var.name_prefix}*"
    ]
  }
  statement {
    effect = "Allow"
    actions = [
      "iam:PassRole"
    ]
    resources = [
      aws_iam_role.opensearch_snapshot_role.arn,
      aws_iam_role.opensearch_master_user_role.arn,
      aws_iam_role.glue_job_role.arn
    ]
  }
}

#attach this policy to opensearch snapshot role
resource "aws_iam_role_policy" "opensearch_snapshot_policy" {
  name = "opensearch-snapshot-policy"
  role = aws_iam_role.opensearch_snapshot_role.name
  policy = data.aws_iam_policy_document.opensearch_snapshot_policy.json
}



data "aws_iam_policy_document" "glue_job_assume_role_policy" {
  #Add s3 permissions
  statement {
    effect = "Allow"
    actions = [
      "s3:ListBucket",
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:ListBucket",
      "s3:GetBucketLocation",
      "s3:ListBucketMultipartUploads",
      "s3:ListBucketVersions",
      "s3:AbortMultipartUpload",
      "s3:ListMultipartUploadParts"
    ]
    resources = ["${aws_s3_bucket.s3_bucket.arn}",
          "${aws_s3_bucket.s3_bucket.arn}/*"]
  }
  #add passrole permissions on snapshot role
  statement {
    effect = "Allow"
    actions = [
      "iam:PassRole"
    ]
    resources = [
      aws_iam_role.glue_job_role.arn,
      aws_iam_role.opensearch_master_user_role.arn,
      aws_iam_role.opensearch_snapshot_role.arn
    ]
  }
}

resource "aws_iam_role_policy" "master_role_policy" {
  name = "master_role_policy"
  role = aws_iam_role.opensearch_master_user_role.name
  policy = data.aws_iam_policy_document.glue_job_assume_role_policy.json
}