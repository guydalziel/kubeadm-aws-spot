variable "deploy" {
  description = "Deployment context"

  type = object({
    environment = string
    region      = string
  })
}

variable "name" {
  description = "Name of the key pair"
  type        = string
}

variable "public_key" {
  description = "OpenSSH public key material — the contents of e.g. ~/.ssh/k8stest.pub. Generate it with: ssh-keygen -t ed25519 -f ~/.ssh/k8stest"
  type        = string

  validation {
    condition     = can(regex("^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp[0-9]+) ", var.public_key))
    error_message = "public_key must be an OpenSSH public key, starting with \"ssh-ed25519 \", \"ssh-rsa \", or \"ecdsa-sha2-nistp... \"."
  }
}
