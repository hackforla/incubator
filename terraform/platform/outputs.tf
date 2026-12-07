# Not consumed yet. They exist so replacing the literals in modules/container and
# database.tf becomes a rename rather than a re-derivation.

output "vpc_id" {
  value       = aws_vpc.this.id
  description = "the platform VPC -- hardcoded today in modules/container twice"
}

output "vpc_cidr_block" {
  value       = aws_vpc.this.cidr_block
  description = "the VPC CIDR -- hardcoded today as the container ingress rule's source"
}

output "public_subnet_ids" {
  value       = [for s in aws_subnet.public : s.id]
  description = "the two public subnets, holding the load balancer, NAT gateway and RDS instance"
}

output "database_security_group_id" {
  value       = aws_security_group.database.id
  description = "the shared RDS group -- hardcoded today as `vpc_security_group_ids` in database.tf"
}
