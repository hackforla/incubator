# The shared RDS instance's group, incubator-prod-database, went with the instance in
# hackforla/incubator#324.

# The VPC's default group, where the ECS container instances ran until hackforla/incubator#323.
# Nothing uses it now. A default group can't be deleted, so it stays managed; its rules are
# inline because this resource type revokes anything not declared.
resource "aws_default_security_group" "this" {
  vpc_id = aws_vpc.this.id

  # All traffic from anywhere, far from the AWS default of self-referencing ingress. Nothing
  # is attached to the group, so nothing is exposed, but it deserves a separate fix.
  ingress {
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = ["0.0.0.0/0"]
  }
}
