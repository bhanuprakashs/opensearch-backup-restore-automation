import sys
from typing import Dict, Any, Optional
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

# Configure logging
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

@dataclass
class OpenSearchConfig:
    """Configuration for OpenSearch connection"""
    host: str
    region: str
    index: str
    iam_master_user_arn: str

class OpenSearchConnector:
    """Handles OpenSearch connection and authentication"""
    
    def __init__(self, config: OpenSearchConfig):
        self.config = config
        self.client = self._create_client()

    def _create_client(self) -> OpenSearch:
        """Create and return OpenSearch client with AWS authentication"""
        try:
            sts_client = boto3.client('sts')
            assumed_role = sts_client.assume_role(
                RoleArn=self.config.iam_master_user_arn,
                RoleSessionName="SessionGlueJob"
            )
            credentials = assumed_role['Credentials']
            
            awsauth = AWS4Auth(
                credentials['AccessKeyId'],
                credentials['SecretAccessKey'],
                self.config.region,
                'es',
                session_token=credentials['SessionToken']
            )
            
            return OpenSearch(
                hosts=[{'host': self.config.host, 'port': 443}],
                http_auth=awsauth,
                use_ssl=True,
                verify_certs=True,
                connection_class=RequestsHttpConnection,
                retry_on_timeout=True,
                timeout=300,
                max_retries=0
            )
        except Exception as e:
            logger.error(f"Failed to create OpenSearch client: {str(e)}")
            raise

class OpenSearchSnapshotManager:
    """Manages OpenSearch snapshot operations including creation, restoration, and deletion."""

    def __init__(self, client: OpenSearch):
        self.client = client

    def register_repository(
        self, 
        repository_name: str, 
        bucket_name: str, 
        role_arn: str, 
        base_path: str
    ) -> Dict[str, Any]:
        """Register an S3 repository for snapshots."""
        body = {
            "type": "s3",
            "settings": {
                "bucket": bucket_name,
                "role_arn": role_arn,
                "base_path": base_path
            }
        }

        try:
            response = self.client.snapshot.create_repository(
                repository=repository_name,
                body=body
            )
            logger.info(f"Successfully registered repository: {repository_name}")
            return response
        except Exception as e:
            logger.error(f"Error registering repository: {str(e)}")
            raise

    def create_snapshot(
        self, 
        repository_name: str, 
        snapshot_name: str, 
        index_name: Optional[str] = None
    ) -> Dict[str, Any]:
        """Create a snapshot of specified indices."""
        body = {
            "ignore_unavailable": False,
            "include_global_state": False
        }
        
        if index_name:
            body["indices"] = index_name
            
        try:
            response = self.client.snapshot.create(
                repository=repository_name,
                snapshot=snapshot_name,
                body=body
            )
            logger.info(f"Successfully created snapshot: {snapshot_name}")
            return response
        except Exception as e:
            logger.error(f"Error creating snapshot: {str(e)}")
            raise

    def get_snapshot_status(self, repository_name: str, snapshot_name: str) -> Dict[str, Any]:
        """Get the status of a specific snapshot."""
        try:
            response = self.client.snapshot.status(
                repository=repository_name,
                snapshot=snapshot_name
            )
            return response
        except Exception as e:
            logger.error(f"Error getting snapshot status: {str(e)}")
            raise

    def list_snapshots(self, repository_name: str) -> Dict[str, Any]:
        """List all snapshots in a repository."""
        try:
            response = self.client.snapshot.get(
                repository=repository_name,
                snapshot="_all"
            )
            return response
        except Exception as e:
            logger.error(f"Error listing snapshots: {str(e)}")
            raise

    def delete_snapshot(self, repository_name: str, snapshot_name: str) -> Dict[str, Any]:
        """Delete a specific snapshot."""
        try:
            response = self.client.snapshot.delete(
                repository=repository_name,
                snapshot=snapshot_name
            )
            logger.info(f"Successfully deleted snapshot: {snapshot_name}")
            return response
        except Exception as e:
            logger.error(f"Error deleting snapshot: {str(e)}")
            raise

    def restore_snapshot(
        self, 
        repository_name: str, 
        snapshot_name: str, 
        rename_index_replacement: str
    ) -> Dict[str, Any]:
        """Restore a snapshot with index renaming."""
        body = {
            "ignore_unavailable": False,
            "include_global_state": False,
            "indices": "-.plugin*,-.kibana*,-.opendis*,-.ql-data*",
            "rename_pattern": "(.+)",
            "rename_replacement": rename_index_replacement
        }
        
        try:
            response = self.client.snapshot.restore(
                repository=repository_name,
                snapshot=snapshot_name,
                body=body
            )
            logger.info(f"Successfully restored snapshot: {snapshot_name}")
            return response
        except Exception as e:
            logger.error(f"Error restoring snapshot: {str(e)}")
            raise

def main():
    try:
        # Initialize Glue context
        args = getResolvedOptions(sys.argv, ['JOB_NAME'])
        sc = SparkContext()
        glue_context = GlueContext(sc)
        spark = glue_context.spark_session
        job = Job(glue_context)
        job.init(args['JOB_NAME'], args)

        # Configuration
        config = OpenSearchConfig(
            host='yourOpensearchHost.us-east-1.es.amazonaws.com', #update your opensearch host
            region='us-east-1',
            index='index_01',
            iam_master_user_arn='arn:aws:iam::XXXXXXXXXX:role/opensearch-master-user-role' #update IAM master role
        )

        # Initialize components
        connector = OpenSearchConnector(config)
        snapshot_manager = OpenSearchSnapshotManager(connector.client)

        # Register repository
        snapshot_manager.register_repository(
            repository_name="opensearch-snapshot-repo",
            bucket_name="your-s3-bucket", # update S3 bucket
            role_arn="arn:aws:iam::XXXXXXXXXX:role/opensearch-snapshot-role", #update IAM Snapshot role
            base_path="opensearch-snapshot-folder"
        )

        # Create snapshot
        snapshot_name = f"snapshot_{config.index}_{datetime.now().strftime('%Y%m%d_%H%M%S')}"
        logger.info(f"Creating snapshot: {snapshot_name}")

        snap_response = snapshot_manager.create_snapshot(
            repository_name="opensearch-snapshot-repo",
            index_name=config.index,
            snapshot_name=snapshot_name
        )

        # Get snapshot status
        status = snapshot_manager.get_snapshot_status(
            repository_name="opensearch-snapshot-repo",
            snapshot_name=snapshot_name
        )
        logger.info(f"Snapshot status: {status}")

        # Restore snapshot
        response = snapshot_manager.restore_snapshot(
            repository_name="opensearch-snapshot-repo",
            snapshot_name=snapshot_name,
            rename_index_replacement="index_02"
        )
        logger.info(f"Restore response: {response}")

        job.commit()
        logger.info("Job completed successfully")

    except Exception as e:
        logger.error(f"Job failed: {str(e)}")
        raise

if __name__ == "__main__":
    main()
