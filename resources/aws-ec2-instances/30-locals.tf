locals {
  control_node = {
    name       = "k8s-control-1"
    public_ip  = aws_instance.k8s["k8s-control-1"].public_ip
    private_ip = aws_instance.k8s["k8s-control-1"].private_ip
  }

  worker_nodes = [
    for name, inst in aws_instance.k8s :
    {
      name       = name
      public_ip  = inst.public_ip
      private_ip = inst.private_ip
    }
    if name != "k8s-control-1"
  ]

  vpc     = module.network.vpc
  subnets = module.network.subnets.by_layer["public"]
}
