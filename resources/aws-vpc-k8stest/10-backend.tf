terraform {
  backend "s3" {
    bucket       = "gwd-tf-state-5no4q9"
    key          = "testing/aws/network/vpc/k8stest/terraform.tfstate"
    region       = "eu-west-2"
    encrypt      = true
    use_lockfile = true
  }
}
