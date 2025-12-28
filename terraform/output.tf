output "domain_name" {
    value = "${var.name_prefix}-${local.domain}"
  
}
output "vpc_id" {
  value = data.aws_vpc.myvpc.id
}