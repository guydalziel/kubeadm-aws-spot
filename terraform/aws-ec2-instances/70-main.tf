data "aws_ami" "this" {
  most_recent = true
  owners      = ["792107900819"] # Rocky Linux official

  filter {
    name   = "name"
    values = ["Rocky-10-EC2-Base-*aarch64*"]
  }
}

module "network" {
  source = "git::https://gitlab.com/dalziel-engineering/automation/iac/terraform/modules/aws-vpc-lookup.git?ref=main"

  selector = {
    tags = {
      Vpc         = "k8stest"
      Environment = "testing"
    }
  }

  layers = ["public"]

  subnet_tag_keys = {
    layer = "SubnetType"
  }
}

module "sg_k8s_cluster" {
  source = "git::https://gitlab.com/dalziel-engineering/automation/iac/terraform/modules/aws-security-group.git?ref=v0.1.0"

  name        = "k8s-cluster-sg"
  description = "Kubernetes cluster security group"
  vpc_id      = local.vpc.id

  rules = {
    in_kube_api    = { direction = "ingress", type = "cidr", protocol = "tcp", ports = "6443", cidr_ipv4 = local.vpc.cidr_block, description = "Kube API Access" }
    in_kubelet_api = { direction = "ingress", type = "cidr", protocol = "tcp", ports = "10250", cidr_ipv4 = local.vpc.cidr_block, description = "Kubelet API" }
    in_node_tcp    = { direction = "ingress", type = "cidr", protocol = "tcp", ports = "0-65535", cidr_ipv4 = local.vpc.cidr_block, description = "Allow node-to-node comms" }
    in_calico_ipip = { direction = "ingress", type = "cidr", protocol = "4", ports = "0", cidr_ipv4 = local.vpc.cidr_block, description = "Calico IPIP overlay" }
    in_ssh         = { direction = "ingress", type = "cidr", protocol = "tcp", ports = "22", cidr_ipv4 = var.admin_cidr, description = "SSH" }

    out_all = { direction = "egress", type = "cidr", protocol = "all", cidr_ipv4 = "0.0.0.0/0", description = "Allow outbound" }
  }
}

resource "aws_instance" "k8s" {
  for_each = var.instances

  ami                         = data.aws_ami.this.id
  instance_type               = coalesce(each.value.instance_type, var.defaults.instance_type)
  subnet_id                   = local.subnets.by_number["1"].id
  private_ip                  = each.value.private_ip
  vpc_security_group_ids      = [module.sg_k8s_cluster.security_group_id]
  associate_public_ip_address = true
  key_name                    = coalesce(each.value.key_pair, var.defaults.key_pair)

  # Spot instance configuration
  instance_market_options {
    market_type = "spot"

    spot_options {
      max_price = var.spot_max_price
    }
  }

  tags = {
    Name = each.key
  }

  lifecycle {
    precondition {
      condition     = contains(keys(local.subnets.by_number), "1")
      error_message = "VPC lookup did not return a public subnet numbered \"1\" — check that aws-vpc-k8stest tags its first public subnet SubnetNumber = \"1\"."
    }
  }
}

resource "local_file" "ansible_inventory" {
  content = templatefile("${path.module}/../../templates/inventory.yml.tmpl", {
    control_public_ip    = local.control_node.public_ip
    control_private_ip   = local.control_node.private_ip
    workers              = local.worker_nodes
    ssh_private_key_file = var.ssh_private_key_file
    vpc_cidr             = local.vpc.cidr_block
  })
  filename = "${path.module}/inventory.yml"
}
