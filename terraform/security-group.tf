resource "aws_security_group" "glue_sg" {
    name = "glue_sg"
    description = "Security group for Glue"
    vpc_id = data.aws_vpc.myvpc.id 
    egress {
        from_port = 0
        to_port = 0
        protocol = "-1"
        cidr_blocks = ["0.0.0.0/0"]
    }
    ingress {
        from_port = 0
        to_port = 0
        protocol = "-1"
        self = true
    
    } 
}