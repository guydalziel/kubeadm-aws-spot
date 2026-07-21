variable "region" {
  description = "AWS region for resource deployment"
  type        = string
}

variable "defaults" {
  description = "Default configuration for instances"

  type = object({
    instance_type = string
    key_pair      = string
  })
}

variable "instances" {
  description = "Map of instances to create"

  type = map(object({
    instance_type = optional(string)
    key_pair      = optional(string)
    private_ip    = string
  }))
}

variable "admin_cidr" {
  description = "CIDR allowed SSH access to cluster nodes — your own admin IP, e.g. \"203.0.113.0/32\". Never commit the real value."
  type        = string

  validation {
    condition     = can(cidrhost(var.admin_cidr, 0))
    error_message = "admin_cidr must be a valid IPv4 CIDR block (e.g. \"203.0.113.0/32\")."
  }
}
