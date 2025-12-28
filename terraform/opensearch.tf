
resource "aws_cloudwatch_log_group" "opensearch_log_group_index_slow_logs" {
  name = "/aws/opensearch/${var.name_prefix}-${local.domain}/index-slow"
  retention_in_days = 365
}
resource "aws_cloudwatch_log_group" "opensearch_log_group_search_slow_logs" {
  name = "/aws/opensearch/${var.name_prefix}-${local.domain}/search-slow"
  retention_in_days = 365
}
resource "aws_cloudwatch_log_group" "opensearch_log_group_es_application_logs" {
  name = "/aws/opensearch/${var.name_prefix}-${local.domain}/es-application"
  retention_in_days = 365
}
resource "aws_cloudwatch_log_group" "opensearch_log_group_es_audit_logs" {
  name = "/aws/opensearch/${var.name_prefix}-${local.domain}/es-audit"
  retention_in_days = 365
}

resource "aws_cloudwatch_log_resource_policy" "opensearch_log_resource_policy" {
  policy_name    = "${local.domain}-domain-log-resource-policy"
  policy_document = <<CONFIG
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Service": "es.amazonaws.com"
      },
      "Action": [
        "logs:PutLogEvents",
        "logs:PutLogEventBatch",
        "logs:CreateLogStream"
      ],
      "Resource": [
        "${aws_cloudwatch_log_group.opensearch_log_group_es_application_logs.arn}:*",
        "${aws_cloudwatch_log_group.opensearch_log_group_es_audit_logs.arn}:*",
        "${aws_cloudwatch_log_group.opensearch_log_group_index_slow_logs.arn}:*",
        "${aws_cloudwatch_log_group.opensearch_log_group_search_slow_logs.arn}:*"
      ],
      "Condition": {
        "StringEquals": {
          "aws:SourceAccount": "${data.aws_caller_identity.current.account_id}"
        },
        "ArnLike": {
          "aws:SourceArn": "arn:aws:es:us-east-1:${local.aws_account_id}:domain/${var.name_prefix}-${local.domain}"
        }
      }
    }
  ]
}
CONFIG
}



resource "aws_opensearch_domain" "opensearch" {
    domain_name = "${var.name_prefix}-${local.domain}"
    engine_version = "OpenSearch_${var.engine_version}"
    cluster_config {
      dedicated_master_count = 3
      dedicated_master_type = "m7g.large.search"
      dedicated_master_enabled = true
      instance_type = "c6g.large.search"
      instance_count = 3
      zone_awareness_enabled = true
      zone_awareness_config {
        availability_zone_count = var.zone_awareness_enabled ? length(local.private_subnet_ids) : null
      }
      multi_az_with_standby_enabled = true
    }
    auto_tune_options {
      desired_state = "ENABLED"
      rollback_on_disable = "NO_ROLLBACK"
      use_off_peak_window = true
    }
    advanced_security_options {
      enabled = var.security_options_enabled
      anonymous_auth_enabled = false
      internal_user_database_enabled = false
      master_user_options {
        master_user_arn = aws_iam_role.opensearch_master_user_role.arn
      }
    }
    encrypt_at_rest {
      enabled = true
    }
    domain_endpoint_options {
      enforce_https = true
      tls_security_policy = "Policy-Min-TLS-1-2-2019-07"
    }
    ebs_options {
      ebs_enabled = "true"
      volume_size = "100"
      volume_type = "gp3"
      throughput = 125
      iops = 3000
    }
    log_publishing_options {
      cloudwatch_log_group_arn = aws_cloudwatch_log_group.opensearch_log_group_es_application_logs.arn
      log_type = "ES_APPLICATION_LOGS"
    }
    log_publishing_options {
      #cloudwatch_log_group_arn = "arn:aws:logs:us-east-1:<AWS_ACCOUNT_ID>:log-group:/aws/opensearch/restored-opensearch/es-audit"
      cloudwatch_log_group_arn = aws_cloudwatch_log_group.opensearch_log_group_es_audit_logs.arn
      log_type = "AUDIT_LOGS"
      #enabled = true
    }
    log_publishing_options {
      cloudwatch_log_group_arn = aws_cloudwatch_log_group.opensearch_log_group_index_slow_logs.arn
      log_type = "INDEX_SLOW_LOGS"
    }
    log_publishing_options {
      #cloudwatch_log_group_arn = "arn:aws:logs:us-east-1:<AWS_ACCOUNT_ID>:log-group:/aws/opensearch/restored-opensearch/search-slow"
      cloudwatch_log_group_arn = aws_cloudwatch_log_group.opensearch_log_group_search_slow_logs.arn
      log_type = "SEARCH_SLOW_LOGS"
    }

    node_to_node_encryption {
      enabled = true
    }
    vpc_options {
      subnet_ids = local.private_subnet_ids
      security_group_ids = [aws_security_group.opensearch_security_group.id]
    }
    access_policies = <<CONFIG
    {
        "Version": "2012-10-17",
        "Statement": [
                {
                    "Action": ["es:*"],
                    "Principal": "*",
                    "Effect": "Allow",
                    "Resource": ["arn:aws:es:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:domain/${var.name_prefix}-${local.domain}/*"]
                }
            ]
    }
    CONFIG
}

resource "aws_security_group" "opensearch_security_group" {
    name = "${local.domain}-sg"
    vpc_id = data.aws_vpc.my_vpc.id
    ingress {
        from_port = 443
        to_port = 443
        protocol = "tcp"
        self = true
    }

    ingress {
        from_port = 443
        to_port = 443
        protocol = "tcp"
        security_groups = [ aws_security_group.glue_sg.id ]
    }
    
  
}

