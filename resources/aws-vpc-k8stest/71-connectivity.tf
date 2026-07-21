# Gateways
# ----------------------------

# Internet Gateway

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id

  tags = {
    Name = format("%s-gw-inet", var.vpc.name)
  }
}

# NAT Gateway

# Note: A single NAT GW for all private subnets creates an SPOF. Use one per
# AZ when high availability is required.

resource "aws_eip" "nat" {
  domain = "vpc"

  tags = {
    Name = lower(format("eip-%s-gw-nat-1", var.vpc.name))
  }

  depends_on = [aws_internet_gateway.this]
}

resource "aws_nat_gateway" "this" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.public["1"].id

  tags = {
    Name = lower(format("%s-gw-nat-1", var.vpc.name))
  }
}


# Endpoints
# ----------------------------

resource "aws_vpc_endpoint" "this" {
  for_each = toset(["dynamodb", "s3"])

  service_name      = format("com.amazonaws.%s.%s", var.deploy.region, each.key)
  vpc_id            = aws_vpc.this.id
  route_table_ids   = [for rt in aws_route_table.private : rt.id]
  vpc_endpoint_type = "Gateway"

  tags = {
    Name = lower(format("%s-vpce-%s", var.vpc.name, each.key))
  }
}
