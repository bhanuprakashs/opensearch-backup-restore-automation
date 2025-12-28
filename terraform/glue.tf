resource "aws_glue_connection" "glue_connection" {
    name = join("-", [var.name_prefix, "glue-connection"])
    connection_type = "NETWORK"
    physical_connection_requirements {
      availability_zone = local.private_subnet_info[0].availability_zone
      security_group_id_list = [ aws_security_group.glue_sg.id ]
      subnet_id = local.private_subnet_info[0].subnet_id
    }
  
}
#########################################################
##### Glue job to create and restore opensearch snapshots
#########################################################
#create glue job using above connection
resource "aws_glue_job" "create_and_restore_os_snapshot_job" {
    name = join("-", [var.name_prefix, "create-and-restore-os-snapshot-job"])
    role_arn = aws_iam_role.glue_job_role.arn
    connections = [ aws_glue_connection.glue_connection.name ]
    glue_version = "4.0"
    max_retries = 0
    number_of_workers = 2
    timeout = 60
    worker_type = "G.1X"

    command {
      name = "glueetl"
      script_location = "s3://${aws_s3_bucket.s3_bucket.id}/${aws_s3_object.create_restore_job_script.key}" #join("/", [s3_bucket_name.s3_bucket.bucket, aws_s3_object.create_restore_job_script.id])
      python_version = "3"
    }
    default_arguments = {
      "--conf" = "spark.task.maxFailures=1"
      "--enable-metrics" = "true"
      "--enable-spark-ui" = "true"
      "--enable-job-insights" = "true"
      "--job-language" = "python"
      "--TempDir" = join("", ["s3://", aws_s3_bucket.s3_bucket.id, var.name_prefix, "create-and-restore-os-snapshot-job", "/tmp/"])
      "--enable-auto-scaling" = "false"
      "--enable-glue-datacatalog" = "true"
      "--enable-continuous-cloudwatch-log" = "true"
      "--enable-continuous-log-filter" = "true"
      "--spark-event-logging-path" = join("", ["s3://", aws_s3_bucket.s3_bucket.id, "/spark-history/"])
      "--additional-python-modules" = "boto3==1.35.18,opensearch-py==2.7.1,requests-aws4auth==1.3.1,requests==2.32.3, urllib3==2.2.3, tenacity==9.0.0"
    }
    execution_property {
      max_concurrent_runs = 1
    }
    
}


resource "aws_s3_object" "create_restore_job_script" {
    bucket = aws_s3_bucket.s3_bucket.id
    key = "glue_job_scripts/create_and_restore_os_snapshot.py"
    source = "../glue_job_scripts/create_and_restore_os_snapshot.py"
    etag = filemd5("../glue_job_scripts/create_and_restore_os_snapshot.py")
}

#########################################################
##### Glue job to generate smaple data for glue job
#########################################################
#create glue job using above connection
resource "aws_glue_job" "generate_sample_data_job" {
    name = join("-", [var.name_prefix, "generate-sample-data-job"])
    role_arn = aws_iam_role.glue_job_role.arn
    connections = [ aws_glue_connection.glue_connection.name ]
    glue_version = "4.0"
    max_retries = 0
    number_of_workers = 2
    timeout = 60
    worker_type = "G.1X"

    command {
      name = "glueetl"
      script_location = "s3://${aws_s3_bucket.s3_bucket.id}/${aws_s3_object.generate_sample_data_job_script.key}"
      python_version = "3"
    }
    default_arguments = {
      "--conf" = "spark.task.maxFailures=1"
      "--enable-metrics" = "true"
      "--enable-spark-ui" = "true"
      "--enable-job-insights" = "true"
      "--job-language" = "python"
      "--TempDir" = join("", ["s3://", aws_s3_bucket.s3_bucket.id, var.name_prefix, "generate-sample-data-job", "/tmp/"])
      "--enable-auto-scaling" = "false"
      "--enable-glue-datacatalog" = "true"
      "--enable-continuous-cloudwatch-log" = "true"
      "--enable-continuous-log-filter" = "true"
      "--spark-event-logging-path" = join("", ["s3://", aws_s3_bucket.s3_bucket.id, "/spark-history/"])
      "--additional-python-modules" = "boto3==1.35.18,opensearch-py==2.7.1,requests-aws4auth==1.3.1,requests==2.32.3, urllib3==2.2.3, tenacity==9.0.0"
      "--source_path" = "s3://your-bucket-path/path/"
    }
    execution_property {
      max_concurrent_runs = 1
    }
    
}


resource "aws_s3_object" "generate_sample_data_job_script" {
    bucket = aws_s3_bucket.s3_bucket.id
    key = "glue_job_scripts/generate-sample-data-glue-job.py"
    source = "../glue_job_scripts/generate-sample-data-glue-job.py"
    etag = filemd5("../glue_job_scripts/generate-sample-data-glue-job.py")
}

#########################################################
##### Glue job to load opensearch index 
#########################################################
#create glue job using above connection
resource "aws_glue_job" "load_opensearch_index_job" {
    name = join("-", [var.name_prefix, "load-opensearch-index-job"])
    role_arn = aws_iam_role.glue_job_role.arn
    connections = [ aws_glue_connection.glue_connection.name ]
    glue_version = "4.0"
    max_retries = 0
    number_of_workers = 4
    timeout = 60
    worker_type = "G.2X"

    command {
      name = "glueetl"
      script_location = "s3://${aws_s3_bucket.s3_bucket.id}/${aws_s3_object.load_opensearch_index_job_script.key}"
      python_version = "3"
    }
    default_arguments = {
      "--conf" = "spark.task.maxFailures=1 --conf spark.executor.memory=8g"
      "--enable-metrics" = "true"
      "--enable-spark-ui" = "true"
      "--enable-job-insights" = "true"
      "--job-language" = "python"
      "--TempDir" = join("", ["s3://", aws_s3_bucket.s3_bucket.id, var.name_prefix, "generate-sample-data-job", "/tmp/"])
      "--enable-auto-scaling" = "false"
      "--enable-glue-datacatalog" = "true"
      "--enable-continuous-cloudwatch-log" = "true"
      "--enable-continuous-log-filter" = "true"
      "--spark-event-logging-path" = join("", ["s3://", aws_s3_bucket.s3_bucket.id, "/spark-history/"])
      "--additional-python-modules" = "boto3==1.35.18,opensearch-py==2.7.1,requests-aws4auth==1.3.1,requests==2.32.3, urllib3==2.2.3, tenacity==9.0.0"
      "--host" = aws_opensearch_domain.opensearch.endpoint
      "--iam_master_user_arn"= aws_iam_role.opensearch_master_user_role.arn
      "--region"= "us-east-1"
      "--source_path" = "s3://your-bucket-name/path"
    }
    execution_property {
      max_concurrent_runs = 1
    }
    
}


resource "aws_s3_object" "load_opensearch_index_job_script" {
    bucket = aws_s3_bucket.s3_bucket.id
    key = "glue_job_scripts/load-os-index-glue-job.py"
    source = "../glue_job_scripts/load-os-index-glue-job.py"
    etag = filemd5("../glue_job_scripts/load-os-index-glue-job.py")
}




##########################################
##Restore opensearch snapshot
##########################################

resource "aws_glue_job" "create_opensearch_snapshot_job" {
    name = join("-", [var.name_prefix, "create-opensearch-index-snapshot-job"])
    role_arn = aws_iam_role.glue_job_role.arn
    connections = [ aws_glue_connection.glue_connection.name ]
    glue_version = "4.0"
    max_retries = 0
    number_of_workers = 4
    timeout = 60
    worker_type = "G.2X"

    command {
      name = "glueetl"
      script_location = "s3://${aws_s3_bucket.s3_bucket.id}/${aws_s3_object.create_opensearch_snapshot_index_job_script.key}"
      python_version = "3"
    }
    default_arguments = {
      "--conf" = "spark.task.maxFailures=1 --conf spark.executor.memory=8g"
      "--enable-metrics" = "true"
      "--enable-spark-ui" = "true"
      "--enable-job-insights" = "true"
      "--job-language" = "python"
      "--TempDir" = join("", ["s3://", aws_s3_bucket.s3_bucket.id, var.name_prefix, "generate-sample-data-job", "/tmp/"])
      "--enable-auto-scaling" = "false"
      "--enable-glue-datacatalog" = "true"
      "--enable-continuous-cloudwatch-log" = "true"
      "--enable-continuous-log-filter" = "true"
      "--spark-event-logging-path" = join("", ["s3://", aws_s3_bucket.s3_bucket.id, "/spark-history/"])
      "--additional-python-modules" = "boto3==1.35.18,opensearch-py==2.7.1,requests-aws4auth==1.3.1,requests==2.32.3, urllib3==2.2.3, tenacity==9.0.0"
      "--host" = aws_opensearch_domain.opensearch.endpoint
      "--iam_master_user_arn"= aws_iam_role.opensearch_master_user_role.arn
      "--region"= "us-east-1"
      "--source_path" = "s3://your-bucket-name/path"
    }
    execution_property {
      max_concurrent_runs = 1
    }
    
}


resource "aws_s3_object" "create_opensearch_snapshot_index_job_script" {
    bucket = aws_s3_bucket.s3_bucket.id
    key = "glue_job_scripts/create-os-snapshot-index-glue-job.py"
    source = "../glue_job_scripts/create-os-snapshot-index-glue-job.py"
    etag = filemd5("../glue_job_scripts/create-os-snapshot-index-glue-job.py")
}


resource "aws_glue_trigger" "daily_snapshot_glue_trigger" {
  name     = "daily-snapshot-glue-trigger"
  type     = "SCHEDULED"
  schedule = "cron(0 0 * * ? *)" # This cron expression runs the job every day at midnight

  actions {
    job_name = aws_glue_job.create_opensearch_snapshot_job.name
  }

  start_on_creation = true
}