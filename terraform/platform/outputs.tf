# Not consumed. Nothing is left in the VPC since hackforla/incubator#324.

output "vpc_id" {
  value       = aws_vpc.this.id
  description = "the platform VPC"
}

output "vpc_cidr_block" {
  value       = aws_vpc.this.cidr_block
  description = "the VPC CIDR"
}

output "public_subnet_ids" {
  value       = [for s in aws_subnet.public : s.id]
  description = "the two public subnets"
}
