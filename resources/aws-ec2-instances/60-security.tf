module "sg_k8s_cluster" {
  source = "git::https://gitlab.com/dalziel-engineering/automation/iac/terraform/modules/aws-security-group.git?ref=main"

  name        = "k8s-cluster-sg"
  description = "Kubernetes cluster security group"
  vpc_id      = local.vpc.id

  rules = {
    in_kube_api    = { direction = "ingress", type = "cidr", protocol = "tcp", ports = "6443",    cidr_ipv4 = local.vpc.cidr_block,    description = "Kube API Access" }
    in_kubelet_api = { direction = "ingress", type = "cidr", protocol = "tcp", ports = "10250",   cidr_ipv4 = local.vpc.cidr_block,    description = "Kubelet API" }
    in_node_tcp    = { direction = "ingress", type = "cidr", protocol = "tcp", ports = "0-65535", cidr_ipv4 = local.vpc.cidr_block,    description = "Allow node-to-node comms" }
    in_calico_ipip = { direction = "ingress", type = "cidr", protocol  = "4",  ports = "0",       cidr_ipv4 = local.vpc.cidr_block,    description = "Calico IPIP overlay" }
    in_ssh         = { direction = "ingress", type = "cidr", protocol = "tcp", ports = "22",      cidr_ipv4 = var.admin_cidr,          description = "SSH" }

    out_all = { direction = "egress",  type = "cidr", protocol = "all", cidr_ipv4 = "0.0.0.0/0", description = "Allow outbound" }
  }
}
