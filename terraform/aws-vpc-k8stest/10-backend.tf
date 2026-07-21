terraform {
  # bucket supplied at init time via -backend-config=backend.hcl (gitignored)
  # — see backend.hcl.example
  backend "s3" {
    key          = "testing/aws/network/vpc/k8stest/terraform.tfstate"
    region       = "eu-west-2"
    encrypt      = true
    use_lockfile = true
  }
}
