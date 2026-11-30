# Kubernetes Cheat Sheet

General commands and concepts from the workshop, not tied to a single lab. Look things up here.
For how a command is used in context, see the labs ([Lab 1](lab1-deploy-and-reconcile.md), [Lab 2](lab2-probes-and-rollouts.md), [Lab 3](lab3-resources-and-autoscaling.md), [Lab 4](lab4-configuration-and-storage.md), [Lab 5](lab5-network-and-permissions.md)).

**Convention:** commands use `-n "$NS"`. Set it once in **every** terminal:

| You work… | In every terminal |
|---|---|
| in the workshop (access file from your instructor, see [Setup](lab0-setup.md)) | `export KUBECONFIG=~/team-XX.kubeconfig` and `export NS=team-XX` |
| on your own kind cluster (see the [README](../README.md)) | `export NS=team-01` |

Some commands below need **admin access**. They work on your own kind cluster, but in the workshop
your access file answers them with `Forbidden`. They are marked "admin only".

---

## Concepts

| Term | In one sentence |
|---|---|
| **Cluster** | A set of machines (nodes) plus a control plane that manages them. |
| **Node** | One machine that runs Pods. In kind, a Docker container. Deploying apps doesn't add nodes. |
| **Control plane** | The "brain": API server, etcd (the database), scheduler, controller manager. |
| **Pod** | The smallest unit that runs: one or more containers sharing an IP. Disposable. |
| **Deployment** | "Keep N copies of this Pod template running, and update them safely." Manages ReplicaSets. |
| **ReplicaSet** | Keeps exactly N Pods matching its selector. Created by a Deployment, one per template version. |
| **Service** | A stable name and virtual IP in front of a changing set of Pods, chosen by label selector. |
| **EndpointSlice** | The live list of Pod IPs behind a Service, kept up to date automatically. |
| **Headless Service** | A Service with `clusterIP: None`: no load balancing, DNS points straight at Pods. Used with StatefulSets. |
| **StatefulSet** | Like a Deployment, but each Pod has a stable name and its own storage (`postgres-0`). |
| **DaemonSet** | "Run one copy of this Pod on every node" (e.g. `kube-proxy`, `kindnet`). |
| **Static Pod** | A Pod a node starts by itself from a local file; control plane components are static Pods (`etcd-<node>`). |
| **Namespace** | A named section of the cluster for grouping and permissions. **Doesn't** isolate network traffic by default. |
| **Label / selector** | Key=value tags on objects (`app=api`) and the queries that find them. How objects find each other. |
| **Scheduler** | Picks a node for each new Pod: filter out nodes that don't fit, then score the rest. |
| **Taint** | A mark on a node that keeps Pods off unless they explicitly tolerate it (e.g. the control-plane node). |
| **kubelet** | The agent on each node that starts and stops containers and reports their status. |
| **kube-proxy** | Routes Service traffic to a Pod on each node, choosing one at random per connection. |
| **Reconciliation** | Controllers keep comparing *desired* state (the spec) with *actual* state and fixing the difference. |
| **Desired vs actual** | `spec` = what you want; `status` = what is. You change the spec; controllers change reality. |

### Pod identity: what changes when

| | Pod **replaced** (new Pod object) | Container **restarted** (same Pod) |
|---|---|---|
| Name | new | same |
| UID | **new** | **same** |
| IP | new | same (except after a node restart) |
| `RESTARTS` | 0 | +1 |

**The UID is the reliable test.**

### Pod status values you'll see

| Status | Meaning |
|---|---|
| `Pending` | The Pod object exists but isn't running yet: not scheduled yet (no node), or waiting for resources. |
| `ContainerCreating` | Scheduled; the kubelet is pulling the image or starting the container. |
| `Running` | At least one container is running. (Without a readiness probe this doesn't mean "ready to serve".) |
| `Terminating` | Deletion requested; the container got SIGTERM and has a grace period (default 30 s). |
| `Completed` | The container exited with code 0 (e.g. a clean shutdown). |
| `Error` | The container exited with a non-zero code. |
| `0/1 Running` | The container runs, but its readiness probe fails: **no traffic**. |
| `RESTARTS 1 (12s ago)` | The container in this Pod was restarted once, 12 s ago (same Pod, same UID). |
| `CrashLoopBackOff` | The container keeps failing, and Kubernetes waits longer and longer between restarts. |

### Probes

| Probe | Question it answers | When it fails | Should it check dependencies (DB)? |
|---|---|---|---|
| **startup** | "Has the app finished starting?" | Container restarted once the budget (`failureThreshold × periodSeconds`) is used up. Until it passes, the other two are paused. | no |
| **readiness** | "Should this Pod get traffic right now?" | Removed from the Service endpoints. **No restart.** Comes back by itself. | may |
| **liveness** | "Is the process stuck beyond repair?" | **Container restarted** by the kubelet (same Pod). | **no**: a DB outage would restart everything |

Reaction time ≈ `periodSeconds × failureThreshold`. The `Startup probe failed` warnings during a Pod's first seconds are normal.

### Rolling updates

| Setting | Meaning |
|---|---|
| `maxSurge: 1` | At most 1 extra Pod during the update (needs spare capacity). Default 25%. |
| `maxUnavailable: 0` | Never fewer ready Pods than `replicas`. Default 25%. |
| `progressDeadlineSeconds` | No progress for this long → `Progressing=False ProgressDeadlineExceeded`. Default 600. **Reported, not rolled back.** |
| `preStop` hook | Runs before the container gets SIGTERM, e.g. `sleep 5` so a stopping Pod keeps serving while it's removed from the Service. Also runs on liveness kills. |
| `terminationGracePeriodSeconds` | How long after the stop begins before the kubelet kills the container hard. Default 30. |
| `kubernetes.io/change-cause` | Annotation shown in `rollout history`. |

A rolling update = the Deployment scaling the new ReplicaSet up and the old one down, one step at a time.
The same Pod template always gives the same `pod-template-hash`.

### Requests and limits

| | Request | Limit |
|---|---|---|
| **What it is** | A reservation | A ceiling |
| **Used by** | The **scheduler** (does the Pod fit on a node?) and the **HPA** (= 100%) | The node (kubelet / container runtime) |
| **CPU** | Guaranteed share | Over it: **throttled** (slower, keeps running) |
| **Memory** | Guaranteed amount | Over it: **killed** (`OOMKilled`, exit code 137), restarted in the same Pod |

Units: `100m` = 100 millicores = 0.1 CPU core. `128Mi` = 128 mebibytes. An OOM kill creates **no event**;
it shows in the Pod's `Last State` (`kubectl describe pod`).

### Autoscaling (HorizontalPodAutoscaler)

```
desired replicas = ceil( current replicas × current utilization / target utilization )
```

- Utilization is relative to the **request** (60% of a 100m request = 60m per Pod on average).
- **Tolerance:** if `current / target` is within 0.9–1.1, nothing changes.
- Kept between `minReplicas` and `maxReplicas`.
- Re-checks every 15 s. Scale-up reacts at once; scale-down waits for the stabilization window
  (default 300 s) to avoid flapping.
- While an HPA exists, it **owns `replicas`**. Re-applying a manifest with `replicas:` fights it.
- HPA = more **Pods** on existing nodes. Cluster autoscaler = more **nodes** when Pods are `Pending`.

### Pending

A Pod is `Pending` with `NODE <none>` when the scheduler finds no node that fits. The reason is in the
`FailedScheduling` event, e.g. `0/3 nodes are available: 1 node(s) had untolerated taint(s), 2 Insufficient cpu`.
More replicas don't help; smaller requests or more/bigger nodes do.

### Configuration: ConfigMap and Secret

| | ConfigMap | Secret |
|---|---|---|
| **For** | Non-sensitive settings (banner text, feature flags) | Passwords, tokens, keys |
| **Stored as** | Plain text | **base64-encoded, not encrypted** (anyone who can read it can decode it) |
| **Protected by** | RBAC | RBAC, encryption at rest in etcd, not leaking it (logs, YAML dumps, Git) |

- Used as **env vars** (`configMapKeyRef`, `secretKeyRef`, `envFrom`): read **once at container start**.
  A change needs `kubectl rollout restart`.
- Mounted as **files** (volume): updated after about a minute, but the app must re-read the file.
- A Pod referencing a missing ConfigMap or Secret is stuck in `CreateContainerConfigError`.
- Anyone who can create Pods in a namespace can read its Secrets (by mounting them).
- `kubectl apply` stores the applied file in the `kubectl.kubernetes.io/last-applied-configuration`
  annotation, so a Secret written with `stringData` shows its plain-text values there.

### Storage: PVC, PV, StorageClass

| Object | What it is | Scope |
|---|---|---|
| **PersistentVolumeClaim (PVC)** | A *request* for storage ("1 GiB, one writer") | Namespace |
| **PersistentVolume (PV)** | The actual storage that satisfies a claim | Cluster |
| **StorageClass** | The recipe for creating PVs on demand | Cluster |

- **Reclaim policy `Delete`:** deleting the PVC deletes the PV and the data. Deleting the Pod or the
  StatefulSet keeps the PVC.
- **Access mode `RWO`** (ReadWriteOnce): mounted read-write by one node at a time.
- **Persistence ≠ backup ≠ availability.** Data survives Pod replacement, not PVC deletion or disk loss;
  one replica means downtime on every restart.

### Network and permissions

| | NetworkPolicy | RBAC (Role + RoleBinding) |
|---|---|---|
| **Controls** | Which Pods may **connect** to which (network traffic) | Who may run which **Kubernetes API request** (`kubectl …`) |
| **Selects by** | Pod labels (`podSelector`), namespaces, ports | Identity (user, group, ServiceAccount) |
| **Default** | Everything open, across namespaces | Nothing allowed until bound |
| **Blocked looks like** | Connection `timed out` (packets dropped) | `Error from server (Forbidden)` |

- A NetworkPolicy that **selects** a Pod for ingress blocks everything it doesn't allow. `podSelector`
  in `from` means "Pods with this label **in the same namespace**".
- **Role** = what (resources × verbs) in one namespace. **RoleBinding** = who gets that Role.
  **ClusterRole/ClusterRoleBinding** = the same, cluster-wide (e.g. nodes).
- **ServiceAccount** = an identity for programs (and here, for the workshop's access files).
- `timed out` = dropped by a policy. `refused` = nothing listening on that port.
- `Forbidden` = known identity, no permission. `Unauthorized` = no valid identity (e.g. expired token).
- Whoever can create workloads in a namespace can use its Secrets (a Pod can be given any of them).
- **Pod Security `baseline`** (a namespace label) rejects privileged Pods, host filesystem mounts and
  host networking. It checks **Pods**: a Deployment with a privileged Pod is accepted, but its Pods
  are refused (see the ReplicaSet's events).

### StatefulSet vs Deployment

| | Deployment | StatefulSet |
|---|---|---|
| Pod names | random (`api-79b879b96d-2lrn7`) | stable, numbered (`postgres-0`) |
| Replaced Pod | new name | **same name**, new UID |
| Storage | shared or none | **own PVC per Pod** (`volumeClaimTemplates` → `data-postgres-0`), reattached by name |
| Typical use | stateless apps | databases, anything with identity or its own data |

### Job

A workload that runs **to completion** (e.g. a load test, a migration) instead of forever. Its Pod ends
as `Completed`, and its logs stay readable until the Job is deleted. A Job runs once: to run it again,
delete it and apply it again.

---

## kind (local cluster)

```bash
kind create cluster --config scripts/kind-config.yaml   # create (name comes from the config)
kind get clusters                                       # list clusters
kind load docker-image <image>:<tag> --name campus     # copy a local image into the cluster's nodes
kind delete cluster --name campus                       # delete everything
docker ps                                               # each kind node is a container
```

Scripts for your own kind cluster (admin access):

```bash
./scripts/kind-up.sh                    # create or reuse the cluster, build and load images, deploy postgres into team-01
./scripts/reset-workshop.sh             # back to the very start: manifests (last Git commit) + namespace
./scripts/reset-workshop.sh --files-only   # only undo edits in k8s/
NS=team-01 ./scripts/reset-lab.sh       # only the namespace: start of Lab 1, database kept
./scripts/kind-down.sh                  # delete the cluster
git diff k8s/                           # what have I changed in the manifests?
```

If `kubectl` can't reach the cluster after a reboot, start Docker Desktop first.

---

## Context and versions

```bash
kubectl config current-context          # which cluster kubectl talks to (kind-campus)
kubectl config get-contexts             # all known clusters
kubectl config use-context kind-campus  # switch
kubectl version                         # client and server versions
```

kubectl is supported within **one minor version** of the cluster (e.g. kubectl 1.36–1.38 for a
1.37 cluster). Upgrade with `brew upgrade kubectl`.

---

## Looking at things

```bash
kubectl get nodes -o wide                       # machines, with IPs and OS
kubectl get pods -A -o wide                     # all Pods in all namespaces (admin only)
kubectl -n "$NS" get pods                       # Pods in one namespace
kubectl -n "$NS" get deploy,rs,pods,svc -o wide # several kinds at once
kubectl -n "$NS" get pods -l app=api            # filter by label
kubectl -n "$NS" get pods --show-labels         # show all labels
kubectl get pods -A --field-selector spec.nodeName=campus-worker   # Pods on one node (admin only)
kubectl -n "$NS" describe pod <name>            # details plus recent events, human-readable
kubectl -n "$NS" get pod <name> -o yaml         # the full object (spec + status)
kubectl explain deployment.spec                 # built-in docs for any field
kubectl explain deployment.spec.replicas
```

### Watching live

```bash
kubectl -n "$NS" get pods -w                          # print a line on every change (Ctrl+C to stop)
kubectl -n "$NS" get pods -w --output-watch-events    # add an ADDED / MODIFIED / DELETED column
```

`-w` prints a line whenever *anything* about an object changes, so identical-looking lines are normal.

### Custom columns and JSONPath

In **zsh** (the macOS default), always put the expression in single quotes because of `[0]`.
zsh also treats `#` as a normal word by default, so `cmd   # note` passes `#` and `note` to the command.
Copy commands without trailing comments, or run `setopt interactivecomments`.

```bash
# Name, UID, node, IP
kubectl -n "$NS" get pods -o 'custom-columns=NAME:.metadata.name,UID:.metadata.uid,NODE:.spec.nodeName,IP:.status.podIP'

# Who owns a Pod?
kubectl -n "$NS" get pods -o 'custom-columns=POD:.metadata.name,OWNER-KIND:.metadata.ownerReferences[0].kind,OWNER:.metadata.ownerReferences[0].name'

# One value
kubectl -n "$NS" get pod <name> -o jsonpath='{.metadata.uid}'
```

### Services and endpoints

```bash
kubectl -n "$NS" get svc
kubectl -n "$NS" describe svc api | grep -E 'Selector|Endpoints'
kubectl -n "$NS" get endpointslices -l kubernetes.io/service-name=api

# Which endpoints are ready (= get traffic)?
kubectl -n "$NS" get endpointslices -l kubernetes.io/service-name=api \
  -o 'jsonpath={range .items[*].endpoints[*]}{.targetRef.name} ready={.conditions.ready}{"\n"}{end}'
```

A Pod that fails readiness stays in the EndpointSlice with `ready=false`, so it gets no traffic.

Service DNS names: `api` (same namespace), `api.<namespace>`, or `api.<namespace>.svc.cluster.local`.

### Events: what happened, and who did it

```bash
kubectl -n "$NS" get events --sort-by=.lastTimestamp | tail -20
kubectl -n "$NS" get events --field-selector involvedObject.name=<pod-name>
```

### Nodes

```bash
kubectl describe node <node> | grep Taints     # e.g. control-plane:NoSchedule
```

---

## Changing things

```bash
kubectl -n "$NS" diff -f file.yaml       # preview; exit code 0 = no change, 1 = changes, >1 = error
kubectl -n "$NS" apply -f file.yaml      # create or update from a file (declarative, preferred)
kubectl -n "$NS" apply -f a.yaml -f b.yaml
kubectl -n "$NS" delete -f file.yaml     # delete what the file describes
kubectl -n "$NS" delete pod <name>       # delete one Pod (a Deployment replaces it)
kubectl -n "$NS" delete pod -l app=hello --wait=false   # by label; return immediately
kubectl -n "$NS" rollout status deploy/api               # wait until a Deployment is ready
kubectl -n "$NS" rollout restart deploy/api              # replace all Pods (e.g. after a new image build)
```

Quick experiments (imperative; fine for trying things, use files for real work):

```bash
kubectl create deployment hello --image=nginx --replicas=2
kubectl scale deployment hello --replicas=6
kubectl delete deployment hello
```

**Rule of thumb:** to change what runs, change the **spec** (file, then `apply`). Deleting a managed
Pod is only temporary: its controller recreates it.

---

## Rollouts

```bash
time kubectl -n "$NS" rollout status deploy/api --timeout=90s   # wait and measure; exit 1 if the deadline is exceeded
kubectl -n "$NS" rollout history deploy/api                     # revisions + change-cause
kubectl -n "$NS" rollout history deploy/api --revision=3        # details of one revision
kubectl -n "$NS" rollout undo deploy/api                        # back to the previous revision (as a NEW revision)
kubectl -n "$NS" rollout undo deploy/api --to-revision=2
kubectl -n "$NS" rollout restart deploy/api                     # replace all Pods, same template
kubectl -n "$NS" get rs -l app=api -w --output-watch-events     # watch the two ReplicaSets during an update

# Is the Deployment healthy, or is the rollout stuck?
kubectl -n "$NS" get deploy api -o 'jsonpath={range .status.conditions[*]}{.type}={.status} {.reason}{"\n"}{end}'
```

**After `undo`, fix the file too.** Otherwise the next `apply` brings the bad version back (drift).
Check with `kubectl diff -f …`: no output means file and cluster agree.

---

## Resources and autoscaling

```bash
kubectl -n "$NS" top pods
kubectl -n "$NS" top pods -l app=api
kubectl top nodes
kubectl -n "$NS" get deploy api -o 'jsonpath={.spec.template.spec.containers[0].resources}{"\n"}'
kubectl get nodes -o 'custom-columns=NODE:.metadata.name,CPU:.status.allocatable.cpu,MEM:.status.allocatable.memory'
kubectl describe nodes | grep -A 8 "Allocated resources"   # admin only: empty with a workshop access file

kubectl -n "$NS" get hpa
kubectl -n "$NS" get hpa api -w
kubectl -n "$NS" describe hpa api
kubectl -n "$NS" describe hpa api | sed -n '/^Events:/,$p'

kubectl -n "$NS" get job loadgen
kubectl -n "$NS" logs -f job/loadgen
kubectl -n "$NS" delete job loadgen

kubectl -n "$NS" get pods -o 'custom-columns=NAME:.metadata.name,RESTARTS:.status.containerStatuses[0].restartCount,LAST:.status.containerStatuses[0].lastState.terminated.reason,EXIT:.status.containerStatuses[0].lastState.terminated.exitCode'
```

`top` needs metrics-server, and its values lag 15–60 s. `describe hpa` shows *why*: the metric in % and
millicores, `current / desired` Pods, conditions, and one event per scaling decision. On macOS there's no
`watch`; use `while true; do kubectl -n "$NS" top pods -l app=api; echo; sleep 15; done`.

---

## Configuration and storage

```bash
kubectl -n "$NS" get configmap
kubectl -n "$NS" get configmap app-config -o yaml
kubectl -n "$NS" get configmap app-config -o jsonpath='{.data.BANNER}{"\n"}'
kubectl -n "$NS" get secret
kubectl -n "$NS" get secret db-credentials -o yaml
kubectl -n "$NS" get secret db-credentials -o 'jsonpath={.data.POSTGRES_PASSWORD}' | base64 -d; echo
kubectl -n "$NS" exec deploy/api -- printenv BANNER
kubectl -n "$NS" rollout restart deployment/api
kubectl -n "$NS" get deploy api -o jsonpath='{.spec.template.metadata.annotations}{"\n"}'

kubectl -n "$NS" get statefulset,pod,pvc -l app=postgres
kubectl -n "$NS" get pvc
kubectl -n "$NS" get pvc data-postgres-0 -o 'jsonpath={.metadata.uid} {.spec.volumeName}{"\n"}'
kubectl get pv -o 'custom-columns=PV:.metadata.name,NAMESPACE:.spec.claimRef.namespace,CLAIM:.spec.claimRef.name,RECLAIM:.spec.persistentVolumeReclaimPolicy,SC:.spec.storageClassName'
kubectl get storageclass
kubectl -n "$NS" logs postgres-0 | head -8
```

`get pv` and `get storageclass` are cluster-wide: admin only. With a workshop access file you get `Forbidden`.

Workshop app, reading through the database once per second (Ctrl+C to stop):

```bash
kubectl -n "$NS" exec deploy/client -- python cli.py watch /api/feedback
```

---

## Network and permissions

```bash
kubectl -n "$NS" apply -f k8s/lab5/db-networkpolicy.yaml
kubectl -n "$NS" get networkpolicy
kubectl -n "$NS" describe networkpolicy db-allow-api
kubectl -n "$NS" exec deploy/client -- python cli.py tcp postgres 5432
kubectl -n "$NS" exec deploy/client -- python cli.py tcp postgres.<other-namespace> 5432

kubectl -n "$NS" auth whoami
kubectl -n "$NS" auth can-i list pods
kubectl -n "$NS" auth can-i create pods --subresource=exec
kubectl auth can-i list nodes
kubectl -n "$NS" auth can-i --list
kubectl -n "$NS" get role,rolebinding
kubectl -n "$NS" describe role student
```

`auth can-i` with `pods/exec` always says `no`; use `--subresource=exec`. Admin only:
`kubectl auth can-i … --as=system:serviceaccount:<ns>:<name>` (impersonation needs admin rights).

Running the workshop yourself (admin access): access files per team, database per team, backups:

```bash
./scripts/make-team-access.sh team-01 team-02
./scripts/make-team-access.sh team-01 --revoke
./scripts/deploy-db.sh team-01 team-02
./scripts/backup-db.sh team-01 team-02
./scripts/restore-db.sh team-01 backups/team-01-<time>.sql
./scripts/restore-db.sh team-01 backups/team-01-<time>.sql --recreate
```

Students: `export KUBECONFIG=~/team-XX.kubeconfig` in every terminal. After the workshop, end all
access with `--revoke` for every team namespace.

---

## Waiting for things (instead of guessing)

```bash
kubectl -n "$NS" wait --for=condition=Ready pod/<name> --timeout=60s
kubectl -n "$NS" wait --for=condition=Ready=false pod/<name> --timeout=30s
kubectl -n "$NS" wait --for=delete pod/<name> --timeout=60s
kubectl -n "$NS" wait --for=jsonpath='{.status.containerStatuses[0].restartCount}'=1 pod/<name> --timeout=60s
```

---

## Logs

```bash
kubectl -n "$NS" logs -f deploy/client           # follow (Ctrl+C stops the view only)
kubectl -n "$NS" logs deploy/client --tail=20    # last 20 lines
kubectl -n "$NS" logs deploy/client --since=1m   # last minute
kubectl -n "$NS" logs <pod-name>                 # one specific Pod
kubectl -n "$NS" logs -f deploy/client | grep -A3 'last 10s'   # filter
```

`logs deploy/X` picks **one** Pod of the Deployment. Right after a restart it may pick the old,
still-terminating Pod (`Found 2 pods, using pod/…`); use the Pod name instead.

---

## Getting inside

```bash
kubectl -n "$NS" exec deploy/client -- python cli.py info    # run a command in a Pod
kubectl -n "$NS" exec -it <pod> -- sh                        # interactive shell
kubectl -n "$NS" port-forward svc/api 8080:80                # localhost:8080 → one Pod behind the Service
```

```bash
kubectl -n "$NS" port-forward pod/<name> 8080:8080           # straight to one Pod, even a not-ready one
kubectl -n "$NS" exec <pod> -- touch /tmp/fail-readiness     # workshop app: break readiness (rm to restore)
kubectl -n "$NS" exec <pod> -- touch /tmp/fail-liveness      # workshop app: break liveness (cleared by the restart)
```

`port-forward` is a debugging tunnel to **one** Pod, even when given a Service. It doesn't load-balance,
and it breaks (`error: lost connection to pod`) if that Pod goes away.

Workshop app helper (`cli.py`, inside any campus-feedback container):

```bash
kubectl -n "$NS" exec deploy/client -- python cli.py info
kubectl -n "$NS" exec deploy/client -- python cli.py add "Great lecture"
kubectl -n "$NS" exec deploy/client -- python cli.py list
```

---

## Terminal layout for labs

| Terminal | Runs |
|---|---|
| **A** | Commands |
| **B** | `kubectl -n "$NS" get pods -l app=api -o wide -w --output-watch-events` |
| **C** | `kubectl -n "$NS" logs -f deploy/client \| grep -A3 'last 10s'` |

VS Code: **Cmd+\\** splits the terminal. Run `export NS=...` in each one.
