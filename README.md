# CLO835 Project 10 — Mini Multi-Tenant Kubernetes Cluster

This project runs three tenants on one Kubernetes cluster. Each tenant has its own namespace, developer ServiceAccount, RBAC permissions, ResourceQuota, LimitRange, Secret, and two-replica Nginx Deployment.

The goal is to share the cluster without letting one tenant's developer read another tenant's Secrets or consume resources beyond its assigned quota.

## Architecture

- One Kubernetes control plane and two worker nodes.
- Tenant namespaces (tenant-<mystudentID>-a/b/c): `tenant-108142266-a`, `tenant-108142266-b`, and `tenant-108142266-c`.
- Each tenant runs `web-108142266` with two `nginx:1.27` replicas.
- Each tenant has a `dev-a`, `dev-b`, or `dev-c` ServiceAccount with a namespace-scoped Role and RoleBinding.
- ResourceQuotas limit total requests, limits, Pods and Secrets. LimitRanges supply default CPU and memory requests/limits to containers.

The project was also tested on a three-node AWS EC2 kubeadm cluster. The `kind` option is retained for the original project environment.

## Files

| File | Purpose |
| --- | --- |
| `kind-config.yaml` | One control-plane and two-worker kind configuration |
| `bootstrap.sh` | Applies the tenant resources, waits for Nginx, creates kubeconfigs and prints the access matrix |
| `mint-kubeconfig.sh` | Creates a two-hour tenant ServiceAccount kubeconfig |
| `manifests/` | Namespaces, ServiceAccounts, RBAC, quotas, limits, Secrets, Deployments and rejection test |
| `scripts/08-authz-matrix.sh` | Checks all nine developer/namespace authorization combinations |
| `runbook.md` | Setup, verification, troubleshooting and repair commands |
| `evidence/` | Actual bootstrap timing and authorization-matrix text logs |

## Requirements

For kind: Docker, kind, kubectl, Bash and access to Docker Hub. 
For the pre-existing AWS kubeadm setup: kubectl and administrator access on the control-plane node.

## Run

For a new kind cluster, from this repository:

```bash
bash bootstrap.sh kind
```

For the existing AWS kubeadm cluster, **on the control-plane EC2 instance**:

```bash
bash bootstrap.sh aws
```

Both modes apply the three tenants and print the expected matrix:

```text
Developer    Tenant A   Tenant B   Tenant C
 dev-a        yes        no         no
 dev-b        no         yes        no
 dev-c        no         no         yes
```

For testing, verification, and troubleshooting commands, refer to runbook.md.

## Important notes

- `kubeconfigs/` and tokens are ignored by Git. Never commit them.
- ServiceAccount tokens expire after two hours; run `bootstrap.sh` again or export `STUDENT_ID=108142266` and rerun `bash mint-kubeconfig.sh a` (or `b` / `c`) to renew.
- Pod placement across workers may change; check `kubectl get pods -A -o wide` before describing placement.
- The over-quota Pod should be rejected by Kubernetes. That failure is intentional.
