# Mini Multi-Tenant Cluster — Runbook

Run the commands from the root of `CLO835-Final-Project` on the machine whose `kubectl` context points to the target cluster. For AWS, that is the control-plane EC2 instance. Commands below use my student ID `108142266` and the existing project files.

## 1. Deploy the tenants

Check the cluster first:

```bash
kubectl config current-context
kubectl get nodes
```

For an existing AWS kubeadm cluster:

```bash
bash bootstrap.sh aws
```

For a local kind cluster (Docker, kind and kubectl installed):

```bash
bash bootstrap.sh kind
```

Success means all three namespaces are `Active`, all three Nginx Deployments roll out, all three kubeconfigs are created, and the authorization matrix prints `yes` only on the diagonal.

```bash
kubectl get namespaces -l owner=108142266
kubectl get deployments -A
kubectl get pods -A -o wide
kubectl get secrets,resourcequota,limitrange -A
```

## 2. Generate a tenant kubeconfig

`bootstrap.sh` sets and exports `STUDENT_ID`. To run the token script separately:

```bash
export STUDENT_ID=108142266
bash mint-kubeconfig.sh a
bash mint-kubeconfig.sh b
bash mint-kubeconfig.sh c
```

Verify the identity and normal access:

```bash
kubectl --kubeconfig kubeconfigs/tenant-a.kubeconfig auth whoami
kubectl --kubeconfig kubeconfigs/tenant-a.kubeconfig get pods
```

The username should be `system:serviceaccount:tenant-108142266-a:dev-a`. Tokens last two hours; regenerate them if authentication expires. Keep kubeconfigs out of Git.

## 3. Check isolation

```bash
export STUDENT_ID=108142266
bash scripts/08-authz-matrix.sh
```

Expected:

```text
Developer    Tenant A   Tenant B   Tenant C
dev-a        yes        no         no
dev-b        no         yes        no
dev-c        no         no         yes
```

Read Tenant A's own Secret, then try Tenant B's Secret using **the same Tenant A kubeconfig**:

```bash
kubectl --kubeconfig kubeconfigs/tenant-a.kubeconfig get secret secret-108142266-a -n tenant-108142266-a
kubectl --kubeconfig kubeconfigs/tenant-a.kubeconfig get secret secret-108142266-b -n tenant-108142266-b
```

The first should succeed; the second should return `Error from server (Forbidden)` because `dev-a` has no RoleBinding in Tenant B's namespace.

To verify the value inside Tenant A's own Secret:

```bash
kubectl --kubeconfig kubeconfigs/tenant-a.kubeconfig get secret secret-108142266-a -n tenant-108142266-a -o jsonpath='{.data.owner}' | base64 -d; echo
```

Expected owner value: `108142266-tenant-a`.

## 4. Check ResourceQuota

```bash
kubectl get resourcequota -A
kubectl describe resourcequota quota-a -n tenant-108142266-a
kubectl describe resourcequota quota-b -n tenant-108142266-b
kubectl describe resourcequota quota-c -n tenant-108142266-c
```

Tenant A has 500m requested CPU / 512Mi requested memory, 1 CPU limit / 1Gi memory limit, five Pods and five Secrets. Tenant B is double A; Tenant C is half A (the odd object counts are rounded down).

Try the deliberate over-quota Pod:

```bash
sed 's/__STUDENT_ID__/108142266/g' manifests/09-overquota-pod.yaml | kubectl apply -f -
```

Expected: `Forbidden`, `exceeded quota: quota-c`, and the exceeded resources. This is a successful rejection, **not a failed setup**. Check Tenant C still has only its two running Nginx Pods:

```bash
kubectl get pods -n tenant-108142266-c
```

## 5. Check LimitRange defaults

Use Tenant A for this test because Tenant C's two-Pod quota is already full.

```bash
kubectl run test --image=nginx:1.27 -n tenant-108142266-a
kubectl get pod test -n tenant-108142266-a -o jsonpath='{.spec.containers[0].resources}'; echo
kubectl delete pod test -n tenant-108142266-a
```

Expected default requests: `cpu: 100m`, `memory: 64Mi`; default limits: `cpu: 200m`, `memory: 128Mi`. The LimitRange fills these at Pod admission, even though the Pod command has no resources block. Remove `test` afterward.

## 6. Break and repair Tenant A's RoleBinding

**Before the break**, confirm Tenant A can read its own Secret:

```bash
kubectl --kubeconfig kubeconfigs/tenant-a.kubeconfig get secret secret-108142266-a -n tenant-108142266-a
```

Remove only Tenant A's binding:

```bash
kubectl delete rolebinding tenant-dev-binding -n tenant-108142266-a
```

The same Secret read should now return `Forbidden`:

```bash
kubectl --kubeconfig kubeconfigs/tenant-a.kubeconfig get secret secret-108142266-a -n tenant-108142266-a
```

Inspect the Role and RoleBinding:

```bash
kubectl get role,rolebinding -n tenant-108142266-a
kubectl describe role tenant-dev -n tenant-108142266-a
kubectl describe rolebinding tenant-dev-binding -n tenant-108142266-a
```

The Role still exists but the RoleBinding has been deleted. Restore from the committed RBAC file:

```bash
sed 's/__STUDENT_ID__/108142266/g' manifests/03-rbac.yaml | kubectl apply -f -
```

Confirm the Secret can be read again and the matrix is unchanged:

```bash
kubectl --kubeconfig kubeconfigs/tenant-a.kubeconfig get secret secret-108142266-a -n tenant-108142266-a
export STUDENT_ID=108142266
bash scripts/08-authz-matrix.sh
```

## 7. Diagnose a different broken policy

First reproduce the reported failure with the affected tenant kubeconfig. Then check, in order (replace `<tenant>` with `a`, `b`, or `c` and set `NS`):

```bash
TENANT=a
NS="tenant-108142266-${TENANT}"
USER="system:serviceaccount:${NS}:dev-${TENANT}"

kubectl auth can-i --list -n "$NS" --as="$USER"
kubectl describe role tenant-dev -n "$NS"
kubectl describe rolebinding tenant-dev-binding -n "$NS"
kubectl describe resourcequota "quota-${TENANT}" -n "$NS"
kubectl describe limitrange "limits-${TENANT}" -n "$NS"
kubectl get events -n "$NS" --sort-by=.lastTimestamp
```

- **`Forbidden: User ... cannot ...`** usually indicates RBAC. Check Role verbs and RoleBinding subject/roleRef.
- **`exceeded quota`** identifies ResourceQuota admission rejection. Compare current `Used` against `Hard`.
- **Resource requests/defaults above quota or a LimitRange minimum/maximum** indicate resource admission/defaulting settings. Inspect the LimitRange together with the quota and Pod events.

Restore the affected known-good manifest:

```bash
# RBAC problem
sed 's/__STUDENT_ID__/108142266/g' manifests/03-rbac.yaml | kubectl apply -f -

# ResourceQuota problem
sed 's/__STUDENT_ID__/108142266/g' manifests/05-resourcequotas.yaml | kubectl apply -f -

# LimitRange problem
sed 's/__STUDENT_ID__/108142266/g' manifests/06-limitranges.yaml | kubectl apply -f -
```

Retry the originally failing tenant command, inspect Pod events if necessary, and rerun the authorization matrix. Existing Pods won't automatically acquire new LimitRange defaults; recreate the relevant test Pod to check new defaults.

## 8. Quota arithmetic versus worker capacity

Configured tenant totals:

| Resource | Tenant A | Tenant B | Tenant C | Total |
| --- | ---: | ---: | ---: | ---: |
| Requested CPU | 500m | 1000m | 250m | **1750m (1.75 CPU)** |
| CPU limits | 1000m | 2000m | 500m | **3500m (3.5 CPU)** |
| Requested memory | 512Mi | 1024Mi | 256Mi | **1792Mi (1.75Gi)** |
| Memory limits | 1024Mi | 2048Mi | 512Mi | **3584Mi (3.5Gi)** |

Check the **actual allocatable** resources on both workers:

```bash
kubectl describe node workernode1 | grep -A8 '^Allocatable:'
kubectl describe node workernode2 | grep -A8 '^Allocatable:'
```

Copy the CPU and memory results into your demo notes or evidence. Quotas are namespace ceilings, not reserved node capacity. Scheduler placement depends on Pod requests and free allocatable capacity; hitting the combined quota ceilings may leave Pods Pending if workers cannot fit their requests. CPU limits can also lead to throttling.

## 9. Final checks

```bash
git log -1 --oneline
kubectl get nodes
kubectl get deployments -A
kubectl get namespaces -l owner=108142266
kubectl get resourcequota -A
export STUDENT_ID=108142266
bash scripts/08-authz-matrix.sh
```

Tenant kubeconfig tokens expire after two hours. Regenerate them using mint-kubeconfig.sh if necessary.
