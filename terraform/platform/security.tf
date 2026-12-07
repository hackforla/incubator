# The shared RDS instance's group. `database.tf` still names it by literal id.
resource "aws_security_group" "database" {
  name        = "incubator-prod-database"
  description = "Ingress and egress for incubator-prod RDS"
  vpc_id      = aws_vpc.this.id

  tags = {
    Name = "incubator-prod-database"
  }
}

# The description says "from vpc" but the CIDR is the internet, and the instance it guards is
# publicly_accessible in a public subnet. Reproduced as deployed; fixing it is separate work.
resource "aws_vpc_security_group_ingress_rule" "database_postgres" {
  security_group_id = aws_security_group.database.id
  description       = "db ingress from vpc"
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 5432
  to_port           = 5432
  ip_protocol       = "tcp"
}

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
