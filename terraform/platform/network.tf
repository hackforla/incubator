locals {
  # The Terragrunt-era tags these resources carry live are deliberately dropped rather than
  # adopted: they name a state file that no longer exists. The apply removes them.
  legacy_tags = {
  }

  public_subnet_cidrs = {
    "us-west-2a" = "10.10.3.0/24"
    "us-west-2b" = "10.10.4.0/24"
  }
}

# Empty since the RDS instance went in hackforla/incubator#324. The private pair, the NAT
# gateway and the load balancer that also lived here were removed with the ECS platform
# in hackforla/incubator#323.
resource "aws_subnet" "public" {
  for_each = local.public_subnet_cidrs

  vpc_id                  = aws_vpc.this.id
  cidr_block              = each.value
  availability_zone       = each.key
  map_public_ip_on_launch = true # the only thing that makes these the public pair

  tags = merge(local.legacy_tags, {
    Name = "incubator-prod-vpc-public-${each.key}"
  })
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id

  tags = merge(local.legacy_tags, {
    Name = "incubator-prod-vpc"
  })
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.this.id
  }

  tags = merge(local.legacy_tags, {
    Name = "incubator-prod-vpc-public"
  })
}

# The VPC's main table: created with the VPC, so `aws_default_route_table`, not
# `aws_route_table`. It carries no tags live and deliberately gets none here.
resource "aws_default_route_table" "main" {
  default_route_table_id = aws_vpc.this.default_route_table_id

  route = [] # no routes beyond the implicit local one; omitting this would leave them unmanaged
}

resource "aws_route_table_association" "public" {
  for_each = aws_subnet.public

  subnet_id      = each.value.id
  route_table_id = aws_route_table.public.id
}
