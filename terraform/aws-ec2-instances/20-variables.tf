variable "deploy" {
  description = "Deployment context"

  type = object({
    environment = string
    region      = string
  })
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

  validation {
    condition     = alltrue([for i in var.instances : can(cidrhost("${i.private_ip}/32", 0))])
    error_message = "every instance private_ip must be a valid IPv4 address."
  }
}

variable "admin_cidr" {
  description = "CIDR allowed SSH access to cluster nodes — your own admin IP, e.g. \"203.0.113.0/32\". Never commit the real value."
  type        = string

  validation {
    condition     = can(cidrhost(var.admin_cidr, 0))
    error_message = "admin_cidr must be a valid IPv4 CIDR block (e.g. \"203.0.113.0/32\")."
  }
}

variable "spot_max_price" {
  description = "Maximum spot price per instance-hour, in USD"
  type        = string
  default     = "0.010"
}

variable "ssh_private_key_file" {
  description = "Path to the SSH private key used to reach the nodes, written into the generated Ansible inventory"
  type        = string
  default     = "~/.ssh/k8stest"
}
