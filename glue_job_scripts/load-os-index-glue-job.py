import sys
from typing import Dict, Any, List, Iterator
from dataclasses import dataclass
from awsglue.transforms import *
from awsglue.utils import getResolvedOptions
from pyspark.context import SparkContext
from awsglue.context import GlueContext
from pyspark.sql.types import *
from pyspark.sql import Row
import boto3
from requests_aws4auth import AWS4Auth
from opensearchpy import OpenSearch, RequestsHttpConnection
from awsglue.job import Job
from datetime import datetime
import logging
import time

# Configure logging
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

# Initialize job parameters with required arguments
args = getResolvedOptions(sys.argv, [
    'JOB_NAME',
    'source_path',
    'host',
    'iam_master_user_arn',
    'region'
])

opensearch_args = {
    "OS_INDEX_NAME": "index_01",
    "OS_NUMBER_SHARDS": 6,
    "OS_NUMBER_REPLICAS": 2,
    "OS_MAX_SIMILAR_RECORDS_PER_GROUP": 5,
    "OS_BATCH_SIZE": 250,
    "RECORD_FIELDS": {
        'cx_prefix': {"type": "keyword"},
        'cx_first_name': {"type": "keyword"},
        'cx_middle_name': {"type": "keyword"},
        'cx_last_name': {"type": "keyword"},
        'cx_generation_qualifier': {"type": "keyword"},
        'cx_gender': {"type": "keyword"},
        'cx_birth_date': {"type": "keyword"},
        "cx_address_line_1": {"type": "keyword"},
        'cx_address_line_2': {"type": "keyword"},
        'cx_city': {"type": "keyword"},
        'cx_state_code': {"type": "keyword"},
        'cx_postal_code': {"type": "keyword"},
        'cx_country_code': {"type": "keyword"},
        'cx_phone': {"type": "keyword"},
        'cx_email_address': {"type": "keyword"},
        'cx_guest_id': {"type": "keyword"}
    },
    "METADATA_FIELDS": {
        'source_name': {"type": "keyword"},
        'source_customer_id': {"type": "keyword"},
        'id_res_last_updated_timestamp': {"type": "date", "format": "strict_date_time"},
        'customer_id': {"type": "keyword"},
        'tx_datetime': {"type": "date", "format": "strict_date_time"},
        'record_created_timestamp': {"type": "date", "format": "strict_date_time"},
        'record_last_updated_timestamp': {"type": "date", "format": "strict_date_time"}
    }
}

def create_opensearch_client(host: str, iam_master_user_arn: str, region: str, port=443):
    # Assume IAM master role for OpenSearch
    sts_client = boto3.client('sts')
    assumed_role_object = sts_client.assume_role(
        RoleArn=iam_master_user_arn,
        RoleSessionName="SessionGlueJob"
    )
    credentials = assumed_role_object['Credentials']

    # Create the AWS4Auth object
    awsauth = AWS4Auth(
        credentials['AccessKeyId'],
        credentials['SecretAccessKey'],
        region,
        'es',
        session_token=credentials['SessionToken']
    )
    
    # Create the OpenSearch client
    opensearch_client = OpenSearch(
        hosts=[{'host': host, 'port': port}],        
        http_auth=awsauth,
        use_ssl=True,
        verify_certs=True,
        connection_class=RequestsHttpConnection,
        retry_on_timeout=True,
        timeout=120,
        max_retries=0
    )

    return opensearch_client

def create_and_update_opensearch_idstore_index(host: str, iam_master_user_arn: str, region: str, 
                                             index_name: str, number_shards: int, number_replicas: int, 
                                             record_fields: dict, metadata_fields: dict):
    opensearch_client = create_opensearch_client(
        host=host,
        iam_master_user_arn=iam_master_user_arn,
        region=region
    )
    if not index_name:
        raise ValueError("index_name parameter cannot be empty or None")
        
    es_index_body = {
        "settings": {
            "index": {
                "number_of_shards": number_shards,
                "number_of_replicas": number_replicas
            },
            "analysis": {
                "filter": {
                    "minhash_filter": {
                        "type": "min_hash",
                        "hash_count": 1,
                        "bucket_count": 512,
                        "hash_set_size": 1,
                        "with_rotation": True
                    }
                },
                "tokenizer": {
                    "ngram_tokenizer": {
                        "type": "ngram",
                        "min_gram": 3,
                        "max_gram": 3,
                        "token_chars": [
                            "letter",
                            "digit"
                        ]
                    }
                },
                "analyzer": {
                    "minhash_analyzer": {
                        "tokenizer": "ngram_tokenizer",
                        "filter": [
                            "minhash_filter"
                        ]
                    }
                }
            }
        },
        "mappings": {
            "dynamic": "strict",
            "properties": {
                "all_sim": {
                    "type": "text",
                    "analyzer": "minhash_analyzer"
                },
                "record_normalized": {
                    "properties": record_fields
                },
                "record_original": {
                    "properties": record_fields
                },
                **metadata_fields
            }
        }
    }
    
    try:
        response = opensearch_client.indices.create(index=index_name, body=es_index_body)
        logger.info(f"Created index: {response}")
    except Exception as e:
        if "resource_already_exists_exception" in str(e):
            logger.info(f"Index {index_name} already exists")
        else:
            raise e

def write_spark_partition_to_opensearch(partition, host, iam_master_user_arn, region, index_name, record_fields, metadata_fields, batch_size):
    opensearch_client = create_opensearch_client(
        host=host,
        iam_master_user_arn=iam_master_user_arn,
        region=region
    )
    
    index_to_write_to = index_name
    bulk_operations = []
    record_fields = record_fields
    metadata_fields = metadata_fields
    batch_size = batch_size

    row_count = 0
    for row in partition:
        row_count += 1
        row_dict = row.asDict(True)
        es_doc = {}
        original_record = {}
        normalized_record = {}

        for column_name, value in row_dict.items():
            if column_name in record_fields or column_name in metadata_fields:
                if column_name.startswith('cx_'):
                    normalized_record[column_name] = value
                else:
                    es_doc[column_name] = value
            elif column_name.startswith('original_'):
                original_record[column_name[len('original_'):]] = value

        es_doc['record_original'] = original_record
        es_doc['record_normalized'] = normalized_record

        operation = {
            "update": {
                "_index": index_to_write_to,
                "_id": es_doc['source_name'] + '_' + es_doc['source_customer_id']
            }
        }
        document = {
            "doc": es_doc,
            "doc_as_upsert": True
        }
        bulk_operations.append(operation)
        bulk_operations.append(document)
        
        if row_count % batch_size == 0:
            print(len(bulk_operations), row_count)
            row_count = 0
            bulk_write_to_opensearch(opensearch_client, bulk_operations)
            bulk_operations = []
            
    if bulk_operations:
        bulk_write_to_opensearch(opensearch_client, bulk_operations)
    opensearch_client.close()

def bulk_write_to_opensearch(opensearch_client, write_dict: dict):
    results = opensearch_client.bulk(body=write_dict)
    if results['errors']:
        raise ValueError(results)
        

def main():
    try:
        # Initialize Spark
        sc = SparkContext()
        glueContext = GlueContext(sc)
        spark = glueContext.spark_session
        job = Job(glueContext)
        job.init(args['JOB_NAME'], args)

        # Create/update OpenSearch index
        create_and_update_opensearch_idstore_index(
            host=args['host'],
            iam_master_user_arn=args['iam_master_user_arn'],
            region=args['region'],
            index_name=opensearch_args['OS_INDEX_NAME'],
            number_shards=opensearch_args['OS_NUMBER_SHARDS'],
            number_replicas=opensearch_args['OS_NUMBER_REPLICAS'],
            record_fields=opensearch_args['RECORD_FIELDS'],
            metadata_fields=opensearch_args['METADATA_FIELDS']
        )

        # Read the parquet file
        logger.info(f"Reading data from: {args['source_path']}")
        df = spark.read.parquet(args['source_path'])

        start_time = datetime.now()
        print(f"Process started at: {start_time.strftime('%Y-%m-%d %H:%M:%S')}")
        
        # Process the data
        df.foreachPartition(
            lambda partition: write_spark_partition_to_opensearch(
                partition,
                host=args['host'],
                iam_master_user_arn=args['iam_master_user_arn'],
                region=args['region'],
                index_name=opensearch_args['OS_INDEX_NAME'],
                record_fields=opensearch_args['RECORD_FIELDS'],
                metadata_fields=opensearch_args['METADATA_FIELDS'],
                batch_size=opensearch_args['OS_BATCH_SIZE']
            )
        )

        end_time = datetime.now()
        duration = end_time - start_time
        print("Successfully processed all partitions")
        print(f"Processing ended at: {end_time.strftime('%Y-%m-%d %H:%M:%S')}")
        print(f"Total execution time: {duration.total_seconds():.2f} seconds")
        print(f"Total execution time: {duration.total_seconds()/60:.2f} minutes")

        job.commit()
        logger.info("Job completed successfully")

    except Exception as e:
        logger.error(f"Job failed: {str(e)}")
        raise

if __name__ == "__main__":
    main()
