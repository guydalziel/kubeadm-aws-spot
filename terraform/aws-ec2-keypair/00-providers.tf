terraform {
  required_version = ">= 1.10.0, < 2.0.0"

  # bucket supplied at init time via -backend-config=backend.hcl (gitignored)
  # — see backend.hcl.example
  backend "s3" {
    key          = "testing/k8stest/cluster/keypair/terraform.tfstate"
    region       = "eu-west-2"
    encrypt      = true
    use_lockfile = true
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.deploy.region
}
