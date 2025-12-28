locals {
    domain = "restored-opensearch"
    region = "us-east-1"
    aws_account_id = data.aws_caller_identity.current.account_id
    private_subnet_ids = slice(data.aws_subnets.private_subnets.ids, 0, min(var.instance_count, 3))
    private_subnet_info = [
        for id, subnet in data.aws_subnet.private_subnets: {
            subnet_id = id
            availability_zone = subnet.availability_zone
        }
    ]
}


data "aws_caller_identity" "current" {}
data "aws_region" "current" {}
data "aws_vpc" "my_vpc" {
    id = var.my_vpc
}

data "aws_subnets" "private_subnets" {
    filter {
      name = "tag:Name"
      values = ["*private*"]
    }
    filter {
        name = "vpc-id"
        values = [data.aws_vpc.my_vpc.id]
    }
}

data "aws_subnet" "private_subnets" {
    for_each = toset(data.aws_subnets.private_subnets.ids)
    id = each.value
}