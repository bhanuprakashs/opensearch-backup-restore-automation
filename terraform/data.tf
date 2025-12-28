data "aws_vpc" "myvpc" {
  # Specify the name of your VPC
  filter {
    name   = "tag:Name"
    values = ["default-vpc"]  # Replace with your VPC name
  }
}