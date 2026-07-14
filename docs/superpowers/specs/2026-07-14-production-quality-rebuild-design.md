# kube-cluster production-quality rebuild — design

**Date:** 2026-07-14
**Status:** Approved (pending user review of this document)

## Goal

Turn kube-cluster into production-quality configuration for a Kubernetes test
cluster that is rebuildable from scratch: from an empty AWS account, one
`ssh-keygen`, three `tofu apply`s, and one `ansible-playbook` run produce a
working 3-node kubeadm cluster reachable with kubectl over an SSH tunnel.

"Production quality" applies to the **code**, not the topology: the cluster
stays a small, cheap, disposable lab (1 control plane + 2 workers on spot).
All 13 gaps documented in the current README are resolved.

## Decisions (from scoping)

| Decision | Choice |
|---|---|
| Quality target | Prod-quality code, lab topology (cost profile unchanged) |
| External modules | Keep module-based direction: fix the `aws-vpc-lookup` call site; write and publish `aws-security-group` to its GitLab repo |
| Cluster bootstrap | Fully automated in Ansible (init, CNI, join, kubeconfig), tagged so node-prep can run alone for manual practice |
| Legacy `vpc-k8stest1` stack | Removed from repo; its sandbox-account infra is out of scope |
| Rebuild approach | Repair in place — keep the four-layer structure and the clean stacks |

## Architecture (unchanged)

- VPC `k8stest`, 10.21.0.0/16, eu-west-2, 3 AZs, public+private /24 subnets,
  IGW, single NAT GW (accepted lab SPOF), S3/DynamoDB gateway endpoints.
- 3× Rocky Linux 10 t4g.small (aarch64) spot instances in public subnet 1:
  `k8s-control-1` (10.21.0.11), `k8s-worker-1` (.12), `k8s-worker-2` (.13).
- kubeadm (K8s 1.36, pinned) + containerd + Calico IPIP
  (pod CIDR 192.168.0.0/16).
- Kube API never exposed publicly; workstation kubectl goes through an SSH
  tunnel to the control node.
- One shared SG: SSH from a single admin CIDR; kube API 6443, kubelet 10250,
  all TCP node-to-node, and IP-in-IP (protocol 4) within the VPC CIDR.

**Migration reality:** the deployed nodes predate the refactor (different VPC,
on-demand x86, inline SG). The rebuild replaces them: destroy the old
instances stack, then apply the repaired stacks cleanly. The cluster is
disposable; nothing on it is preserved.

## Target repo layout

```
kube-cluster/                          git repo (new)
├── .gitignore                         .terraform/, *.tfstate*, *.pem,
│                                      ansible/artifacts/, generated inventory.yml
├── README.md                          rewritten last: architecture + runbook
├── docs/superpowers/specs/            this design; implementation plan
├── resources/
│   ├── aws-ec2-keypair/               public-key-only, state in S3
│   ├── aws-vpc-k8stest/               unchanged (validates clean)
│   └── aws-ec2-instances/             repaired (see below)
├── templates/
│   └── inventory.yml.tmpl             parameterised key path + vpc_cidr var
└── ansible/
    ├── ansible.cfg                    unchanged
    ├── requirements.yml               unchanged
    ├── site.yml                       4 plays: prep → init+CNI → join → verify
    ├── artifacts/                     fetched kubeconfig (gitignored)
    └── roles/
        ├── k8s_node_prep/             verify reboot fact only
        ├── containerd/                idempotency fix
        ├── kfirewall/                 + IPIP and BGP rules
        ├── kubeadm_init/              new
        ├── cni_calico/                new
        ├── kubeadm_join/              new
        └── kubeconfig_fetch/          new
```

External repos touched:

- `gitlab.com/dalziel-engineering/automation/iac/terraform/modules/aws-vpc-lookup`
  — **not modified**; only the call site in this repo changes.
- `gitlab.com/dalziel-engineering/automation/iac/terraform/modules/aws-security-group`
  — currently empty; written from scratch, tested, pushed, tagged `v0.1.0`.
  Local clone under `~/projects/automation/iac/terraform/modules/`.
  Pushing requires the user's GitLab credentials; implementation pauses there
  if none are configured.

## Terraform design

### aws-ec2-keypair (reworked)

- Drop `tls_private_key` and `local_file`. The user runs
  `ssh-keygen -t ed25519 -f ~/.ssh/k8stest` once; the stack takes the public
  key as a variable and creates only `aws_key_pair`.
- No secret in state or repo → state moves to S3 (same bucket
  `gwd-tf-state-5no4q9`, its own key) for consistency with the other stacks.
- Old local tfstate (contains the old private key) and `k8stest.pem` are
  deleted and gitignored.

### aws-vpc-k8stest

Untouched. Already validates clean and matches the deployed VPC.

### aws-security-group module (new, published)

Interface matches the existing call in `60-security.tf`:

- Inputs: `name`, `description`, `vpc_id`,
  `rules = map(object({ direction, type, protocol, ports, cidr_ipv4, description }))`.
- Implementation: one `aws_security_group` plus one
  `aws_vpc_security_group_ingress_rule` / `aws_vpc_security_group_egress_rule`
  per map entry (individually managed rules, not inline). `ports` accepts a
  single port (`"6443"`), a range (`"2379-2380"` / `"0-65535"`), or `"0"` for
  non-port protocols; `protocol` accepts names, `"all"`, or numbers (`"4"`).
- YAGNI: only `type = "cidr"` supported; validation rejects other values.
- Output: `security_group_id`.
- Repo gets README, `examples/`, a `tofu test` smoke test, and tag `v0.1.0`.
  kube-cluster pins `?ref=v0.1.0`.

### aws-ec2-instances (repaired)

1. Adopt the VPC stack's `deploy = { region, environment }` variable
   convention (fixes the tfvars/variable mismatch); provider reads
   `var.deploy.region`.
2. Fix the lookup call:
   `selector.tags = { Vpc = "k8stest", Environment = "testing" }`,
   `layers = ["public"]`, `subnet_tag_keys = { layer = "SubnetType" }`.
3. Fix references: `module.network.vpc`, subnet
   `module.network.subnets.by_layer["public"].by_number["1"].id`.
4. Private IPs move inside the VPC: 10.21.0.11/12/13 (public subnet 1 is
   10.21.0.0/24).
5. SG rules unchanged in content, but the admin SSH IP becomes
   `var.admin_cidr` instead of a hardcoded literal.
6. Template paths fixed: read
   `${path.module}/../../templates/inventory.yml.tmpl`, write
   `${path.module}/inventory.yml` (where ansible.cfg already looks).
7. Spot kept; `max_price` becomes a variable (default `0.010`). AMI lookup
   unchanged (latest official Rocky 10 aarch64).
8. Guardrails: variable validation on `admin_cidr` and instance private IPs;
   a precondition asserting the subnet lookup found subnet number "1", so
   failures name their cause.

## Ansible design

### Inventory template

- `ansible_ssh_private_key_file` becomes a template variable supplied by the
  instances stack (default `~/.ssh/k8stest`) instead of the wrong hardcoded
  path.
- New `all.vars` entry `vpc_cidr`, rendered from Terraform — single source of
  truth for firewall rules and kubeadm config.

### Fixes to existing roles

- **containerd** — the generate-default-config `when` ends in a quoted string
  operand, which is always truthy, so every run regenerates config.toml and
  restarts containerd. Rewrite as a proper boolean expression. Acceptance:
  second run reports `changed=0` and manual config edits survive.
- **kfirewall** — add a permanent rich rule permitting protocol `ipip`
  (protocol 4) from `vpc_cidr`, plus `179/tcp` for Calico BGP, on all nodes.
  (SG already allows overlay traffic; firewalld dropping it is the known
  cause of broken cross-node pod networking.)
- **k8s_node_prep** — the `k8s_node_prep_reboot_required` fact that site.yml
  consumes must be set by the role; add it if missing. No other changes.

### New bootstrap roles (all idempotent)

- **kubeadm_init** (control): renders a version-controlled kubeadm config
  (InitConfiguration + ClusterConfiguration): advertise address = private IP,
  pod CIDR 192.168.0.0/16, `certSANs: [127.0.0.1]` so tunnelled kubectl
  passes TLS verification. Runs `kubeadm init` only if
  `/etc/kubernetes/admin.conf` is absent; waits for the API port.
- **cni_calico** (control): applies a Calico manifest pinned to a concrete
  release (latest stable at implementation time, held in a role default) with
  kubectl; waits for the calico-node DaemonSet rollout.
- **kubeadm_join** (workers): mints a fresh join command on the control node
  (`kubeadm token create --print-join-command`, delegated); joins only if
  `/etc/kubernetes/kubelet.conf` is absent; retries before failing.
- **kubeconfig_fetch** (control → localhost): fetches admin.conf to
  `ansible/artifacts/kubeconfig-k8stest` (gitignored), rewriting the server
  to `https://127.0.0.1:6443` for tunnel use.

### site.yml

Four plays: node prep (all, reboot handling as today) → init + CNI (control)
→ join (workers) → kubeconfig fetch + final assertion that all 3 nodes are
Ready and CoreDNS is Running, with wait/timeout. Tags `prep` and `bootstrap`
let the user run node-prep alone and practise kubeadm by hand.

## Hygiene

- `git init`; `.gitignore` covers `.terraform/`, `*.tfstate*`, `*.pem`,
  `ansible/artifacts/`, generated `inventory.yml`. `.terraform.lock.hcl`
  files are committed.
- Deleted: `resources/vpc-k8stest1/`, stale local tfstate in the instances
  dir (real state is in S3), old keypair state and `k8stest.pem`.
- Pre-commit sweep confirms no key material or state enters git history.
- README rewritten last: architecture + runbook (deploy, SSH tunnel + kubectl
  usage, teardown in reverse order). The gap list goes away.

## Error handling

- Terraform: fail early with named messages — variable validation
  (`admin_cidr`, private IPs), precondition on the subnet lookup; AMI lookup
  failure is self-explanatory.
- Ansible: every wait has an explicit timeout (API port, node Ready, Calico
  rollout); join retries before failing; assertions state what to check when
  they fail.

## Verification (acceptance criteria)

1. Every stack: `tofu fmt -check` and `tofu validate` clean; an immediate
   second `tofu apply` is a no-op (a new Rocky AMI release between runs is
   the one legitimate exception).
2. SG module: `tofu test` passes; example config in its repo.
3. Ansible: `ansible-lint` clean; second `site.yml` run reports `changed=0`.
4. End-to-end: from an empty account — keygen, 3 applies, 1 playbook —
   `kubectl get nodes` over the SSH tunnel shows 3 Ready nodes; a scratch
   nginx pod schedules on a worker and responds (proves overlay networking).
5. Teardown: `tofu destroy` in reverse order leaves nothing orphaned.

## Cost

Unchanged: 3× t4g.small spot + 1 NAT GW + public IPs. The rebuild adds no
billable resources.

## Out of scope

- HA control plane, private-subnet nodes, bastion/SSM, API load balancer.
- Changes to the `aws-vpc-lookup` module itself.
- Destroying the sandbox-account infra behind `vpc-k8stest1`.
- Cluster add-ons beyond Calico and what kubeadm installs (no ingress
  controller, storage classes, monitoring).
