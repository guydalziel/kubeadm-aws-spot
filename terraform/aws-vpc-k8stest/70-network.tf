# VPC

resource "aws_vpc" "this" {
  cidr_block           = var.vpc.cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = var.vpc.name
  }
}

# Subnets

resource "aws_subnet" "public" {
  for_each = local.azs

  vpc_id                  = aws_vpc.this.id
  availability_zone       = each.value.name
  cidr_block              = cidrsubnet(aws_vpc.this.cidr_block, 8, each.value.num - 1)
  map_public_ip_on_launch = true

  tags = {
    Name                     = format("%s-subnet-public-%d", var.vpc.name, each.value.num)
    subnet-type              = "public"
    subnet-number            = tostring(each.value.num)
    "kubernetes.io/role/elb" = "1" # Let K8s discover public subnets for ALBs/NLBs
  }
}

resource "aws_subnet" "private" {
  for_each = local.azs

  vpc_id                  = aws_vpc.this.id
  availability_zone       = each.value.name
  cidr_block              = cidrsubnet(aws_vpc.this.cidr_block, 8, each.value.num + 20)
  map_public_ip_on_launch = false

  tags = {
    Name                              = format("%s-subnet-private-%d", var.vpc.name, each.value.num)
    subnet-type                       = "private"
    subnet-number                     = tostring(each.value.num)
    "kubernetes.io/role/internal-elb" = "1" # Let K8s discover private subnets for internal ALBs/NLBs
  }
}
