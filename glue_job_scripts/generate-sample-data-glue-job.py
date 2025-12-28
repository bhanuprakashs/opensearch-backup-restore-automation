import sys
from typing import List, Tuple, Any
from awsglue.transforms import *
from awsglue.utils import getResolvedOptions
from pyspark.context import SparkContext
from awsglue.context import GlueContext
from pyspark.sql.types import *
import random
from datetime import datetime, timedelta
import uuid
import boto3
from awsglue.job import Job
import logging
from pyspark.sql.functions import col, to_timestamp, date_format
from pyspark.sql.types import *

# Configure logging
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

# Initialize job parameters with required arguments
args = getResolvedOptions(sys.argv, [
    'JOB_NAME',
    'source_path'
])

def convert_timestamps_to_iso(df):
    """
    Convert timestamp fields from '%Y-%m-%d %H:%M:%S' to ISO format
    """
    timestamp_fields = [
        'id_res_last_updated_timestamp',
        'tx_datetime',
        'record_created_timestamp',
        'record_last_updated_timestamp'
    ]
    
    for field in timestamp_fields:
        df = df.withColumn(
            field,
            date_format(
                to_timestamp(col(field), 'yyyy-MM-dd HH:mm:ss'),
                "yyyy-MM-dd'T'HH:mm:ss'Z'"
            )
        )
    
    return df

class DataGenerator:
    """Class to handle sample data generation for Glue job"""

    def __init__(self):
        self.name_options = {
            'first_names': ["John", "Jane", "Michael", "Sarah", "Sam", "Robert"],
            'last_names': ["Smith", "Johnson", "Williams", "Brown", "Jones"],
            'prefixes': ["Mr", "Mrs", "Ms", "Dr", ""],
            'middle_initials': ["A", "B", "C", None],
            'generation_qualifiers': ["Jr", "Sr", "III", None]
        }
        self.cities = ["New York", "Los Angeles", "Chicago", "Houston", "Phoenix"]
        self.states = ["NY", "CA", "IL", "TX", "AZ"]

    def random_date(self, start_date: datetime, end_date: datetime) -> str:
        """Generate a random date between start_date and end_date"""
        time_between = end_date - start_date
        days_between = time_between.days
        random_days = random.randrange(days_between)
        return (start_date + timedelta(days=random_days)).strftime("%Y-%m-%d")

    def generate_address(self) -> Tuple[str, str]:
        """Generate random address lines"""
        address_line_1 = f"{random.randint(100,9999)} Main St"
        address_line_2 = random.choice([f"Apt {random.randint(1,100)}", None])
        return address_line_1, address_line_2

    def generate_contact_info(self) -> Tuple[str, str]:
        """Generate random phone and email"""
        phone = f"{random.randint(100,999)}-{random.randint(100,999)}-{random.randint(1000,9999)}"
        email = f"user{random.randint(1,100)}@example.com"
        return phone, email

    def generate_sample_record(self) -> Tuple[Any, ...]:
        """Generate a single sample record with all fields"""
        current_time = datetime.now()
        address_line_1, address_line_2 = self.generate_address()
        phone, email = self.generate_contact_info()

        return (
            f"source_{random.randint(1,50)}",  # source_name
            f"FCUST_{random.randint(10000,99999)}",  # source_customer_id
            current_time.strftime("%Y-%m-%d %H:%M:%S"),  # id_res_last_updated_timestamp
            str(uuid.uuid4()),  # customer_id
            random.choice(self.name_options['prefixes']),  # cx_prefix
            random.choice(self.name_options['first_names']),  # cx_first_name
            random.choice(self.name_options['middle_initials']),  # cx_middle_name
            random.choice(self.name_options['last_names']),  # cx_last_name
            random.choice(self.name_options['generation_qualifiers']),  # cx_generation_qualifier
            random.choice(["M", "F"]),  # cx_gender
            self.random_date(datetime(1950, 1, 1), datetime(2000, 12, 31)),  # cx_birth_date
            address_line_1,  # cx_address_line_1
            address_line_2,  # cx_address_line_2
            random.choice(self.cities),  # cx_city
            random.choice(self.states),  # cx_state_code
            f"{random.randint(10000,99999)}",  # cx_postal_code
            "US",  # cx_country_code
            phone,  # cx_phone
            email,  # cx_email_address
            f"GUEST_{random.randint(1000,9999)}",  # cx_guest_id
            current_time.strftime("%Y-%m-%d %H:%M:%S"),  # tx_datetime
            (current_time - timedelta(days=random.randint(1,365))).strftime("%Y-%m-%d %H:%M:%S"),  # record_created_timestamp
            current_time.strftime("%Y-%m-%d %H:%M:%S"),  # record_last_updated_timestamp
        )

def main():
    try:
        # Initialize Spark
        sc = SparkContext()
        glueContext = GlueContext(sc)
        spark = glueContext.spark_session
        job = Job(glueContext)
        job.init(args['JOB_NAME'], args)
        
        logger.info(f"Writing data to: {args['source_path']}")
        
        # Initialize manager
        data_generator = DataGenerator()

        # Generate sample records
        logger.info("Generating sample records...")
        data = [data_generator.generate_sample_record() for _ in range(100000)]
        
        #Create and return the schema for the DataFrame"""
        schema = StructType([
            StructField('source_name', StringType(), True),
            StructField('source_customer_id', StringType(), True),
            StructField('id_res_last_updated_timestamp', StringType(), True),
            StructField('customer_id', StringType(), True),
            StructField('cx_prefix', StringType(), True),
            StructField('cx_first_name', StringType(), True),
            StructField('cx_middle_name', StringType(), True),
            StructField('cx_last_name', StringType(), True),
            StructField('cx_generation_qualifier', StringType(), True),
            StructField('cx_gender', StringType(), True),
            StructField('cx_birth_date', StringType(), True),
            StructField('cx_address_line_1', StringType(), True),
            StructField('cx_address_line_2', StringType(), True),
            StructField('cx_city', StringType(), True),
            StructField('cx_state_code', StringType(), True),
            StructField('cx_postal_code', StringType(), True),
            StructField('cx_country_code', StringType(), True),
            StructField('cx_phone', StringType(), True),
            StructField('cx_email_address', StringType(), True),
            StructField('cx_guest_id', StringType(), True),
            StructField('tx_datetime', StringType(), True),
            StructField('record_created_timestamp', StringType(), True),
            StructField('record_last_updated_timestamp', StringType(), True)
        ])



        # Create and write DataFrame
        logger.info("Creating DataFrame and writing to S3...")
        df = spark.createDataFrame(data, schema)

        #convert timestamps to ISO format
        df = convert_timestamps_to_iso(df)
        
        # Write to S3 with optimization
        df.repartition(3).write.mode('overwrite').parquet(args['source_path'])

        job.commit()
        logger.info("Job completed successfully")

    except Exception as e:
        logger.error(f"Error in Glue job: {str(e)}")
        raise

if __name__ == "__main__":
    main()