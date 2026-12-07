/**
 * # platform
 *
 * The shared platform every incubator workload runs on, on both clouds.
 *
 * **AWS:** the VPC and the public subnets, internet gateway and security group the shared RDS
 * instance needs. The ECS cluster, its EC2 capacity, the load balancer, the NAT gateway and
 * their IAM were removed in hackforla/incubator#323, once every project ran on Azure; the rest
 * goes with the database (hackforla/incubator#324). The ECS host was scaled to 0 by hand
 * first, so the cluster had no registered instance when it was deleted.
 *
 * **Azure** (files starting with `azure-`): the resource group `platform`, the App Service
 * plan every project's Web Apps run on, the container registry, and the Entra app
 * registration apps use as the audience when exchanging their identity for AWS
 * credentials. Created, not adopted, in hackforla/incubator#310.
 *
 * A singleton, instantiated once from `terraform/main.tf`. It takes no variables and writes
 * every name as a literal, because the live names do not follow one pattern -- the capacity
 * provider is `incubator-proc-ec2`, typo included.
 *
 * Everything on the AWS side was adopted, not created; the `import` blocks are in
 * `terraform/import.tf`. See hackforla/incubator#184.
 *
 * `database.tf` reads `public_subnet_ids` for the RDS subnet group; the other outputs are
 * not consumed.
 */

resource "aws_vpc" "this" {
  cidr_block           = "10.10.0.0/16"
  enable_dns_hostnames = true
  enable_dns_support   = true
  instance_tenancy     = "default"

  tags = {
    Name = "incubator-prod-vpc"
  }

  # Everything in the account lives in this VPC; a replacement is not recoverable.
  lifecycle {
    prevent_destroy = true
  }
}
