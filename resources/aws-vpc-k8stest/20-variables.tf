variable "deploy" {
  description = "Deployment context"

  type = object({
    environment = string
    region      = string
  })
}

variable "vpc" {
  description = "VPC network"

  type = object({
    name    = string
    cidr    = string
    subnets = optional(number, 3)
  })
}

variable "tags" {
  description = "Additional resource tags"

  type = map(string)

  default  = {}
  nullable = false
}
