locals {
  selected_azs = slice(
    data.aws_availability_zones.available.names,
    0,
    min(var.vpc.subnets, length(data.aws_availability_zones.available.names))
  )

  azs = { for idx, name in local.selected_azs :
    tostring(idx + 1) => {
      name = name
      num  = idx + 1 
    }
  }

  common_tags = merge(
    {
      ManagedBy   = "terraform"
      Environment = var.deploy.environment
      Vpc         = var.vpc.name
    },
    var.tags
  )
}
