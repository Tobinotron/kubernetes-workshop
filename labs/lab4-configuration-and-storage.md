# Lab 4: Configuration and persistent storage

**Time:** 30 minutes. **Roles:** swap driver and observer.

## Step 0: Terminals

If you need new terminals, run this in **each** one first:

```bash
cd ~/kubernetes-workshop
export KUBECONFIG=~/team-XX.kubeconfig
export NS=team-XX
```

> **On your own** (your own kind cluster): skip the `export KUBECONFIG` line, `cd` into your clone of the repo, and use `export NS=team-01`.

| Terminal | Role | Started in |
|---|---|---|
| **A: Commands** | All commands below, unless a step says otherwise | now |
| **B: Pods** | `kubectl -n "$NS" get pods -o wide -w --output-watch-events` (all Pods, including the database) | now |
| **C: Traffic** | Step 2: client summaries. Step 5: database reads | Step 2 |

Start terminal B now (stop the Lab 3 watches with Ctrl+C first):

```bash
kubectl -n "$NS" get pods -o wide -w --output-watch-events
```

Then, in terminal A (the first line is a safety net in case the Lab 3 cleanup was skipped):

```bash
kubectl -n "$NS" delete hpa api --ignore-not-found
kubectl -n "$NS" apply -f k8s/lab4/configmap.yaml -f k8s/lab4/api.yaml
kubectl -n "$NS" rollout status deployment/api --timeout=90s
```

The client Pod contains a small helper, `cli.py`. You run it with `kubectl exec`:

```bash
kubectl -n "$NS" exec deploy/client -- python cli.py info
```

> **Do not delete the PersistentVolumeClaim** (`data-postgres-0`) at any point. That deletes your data.

---

## Step 1: Inspect configuration and credentials

```bash
kubectl -n "$NS" get configmap app-config -o yaml
kubectl -n "$NS" get secret db-credentials -o yaml
```

Which of the two holds the banner text, and which holds the database password? Now decode the password:

```bash
kubectl -n "$NS" get secret db-credentials -o 'jsonpath={.data.POSTGRES_PASSWORD}' | base64 -d; echo
```

Is a Secret encrypted? Who can read it? (These are disposable workshop credentials. Never copy real credentials into an evidence sheet.)

## Step 2: Change the configuration

Find the banner in `k8s/lab4/api.yaml`: how does it get into the container?

Terminal C, follow the client (leave it running until Step 5):

```bash
kubectl -n "$NS" logs -f deploy/client | grep -A3 'last 10s'
```

Edit `k8s/lab4/configmap.yaml` and change the `BANNER` text, then apply only the ConfigMap:

```bash
kubectl -n "$NS" apply -f k8s/lab4/configmap.yaml
```

**Predict:** what will the running Pods show? Wait 30 s, then check a few times (requests go to different Pods):

```bash
kubectl -n "$NS" exec deploy/client -- python cli.py info
kubectl -n "$NS" exec deploy/api -- printenv BANNER
```

Did terminal B show any Pod changes? Now restart the Pods through a rolling update (watch terminals B and C), and check again:

```bash
kubectl -n "$NS" rollout restart deployment/api
kubectl -n "$NS" rollout status deployment/api --timeout=90s
kubectl -n "$NS" exec deploy/client -- python cli.py info
```

## Step 3: Create records

Use your pair number so you can recognise your records:

```bash
kubectl -n "$NS" exec deploy/client -- python cli.py add "Pair XX: first record"
kubectl -n "$NS" exec deploy/client -- python cli.py add "Pair XX: second record"
kubectl -n "$NS" exec deploy/client -- python cli.py list
```

## Step 4: Inspect the database storage

```bash
kubectl -n "$NS" get statefulset,pod,pvc -l app=postgres
kubectl -n "$NS" get pvc
kubectl -n "$NS" get pvc data-postgres-0 -o 'jsonpath={.metadata.uid} {.spec.volumeName}{"\n"}'
kubectl -n "$NS" get pod postgres-0 -o 'jsonpath={.metadata.uid}{"\n"}'
```

Record the PVC UID, the volume name and the Pod UID. The instructor shows the PersistentVolume behind it (a cluster-wide object) and its reclaim policy.

<details>
<summary><b>On your own:</b> the PersistentVolume (needs admin access)</summary>

```bash
kubectl get pv -o 'custom-columns=PV:.metadata.name,NAMESPACE:.spec.claimRef.namespace,CLAIM:.spec.claimRef.name,RECLAIM:.spec.persistentVolumeReclaimPolicy,SC:.spec.storageClassName'
kubectl get storageclass
```

Find the PV with the same name as your PVC's volume. Note its `RECLAIM` policy and its StorageClass. What happens to the data when the PVC is deleted?

</details>

## Step 5: Replace the database Pod

In terminal C, stop the client log (Ctrl+C) and instead read records once per second. (The client log only calls `/api/info`, which never touches the database.)

```bash
kubectl -n "$NS" exec deploy/client -- python cli.py watch /api/feedback
```

**Predict first:** what will the new database Pod be called? Will the records survive? Will the API Pods restart?

In terminal A, delete **only the Pod**:

```bash
kubectl -n "$NS" delete pod postgres-0
```

Watch terminal B until `postgres-0` is `1/1 Running` again, and terminal C for failed reads. Then, in terminal A:

```bash
kubectl -n "$NS" exec deploy/client -- python cli.py list
kubectl -n "$NS" get pvc data-postgres-0 -o 'jsonpath={.metadata.uid} {.spec.volumeName}{"\n"}'
kubectl -n "$NS" get pod postgres-0 -o 'jsonpath={.metadata.uid}{"\n"}'
kubectl -n "$NS" get pods -l app=api
```

Did the API Pods restart? Why not? What did users see during the restart (terminal C)? For how long? Stop the reads in terminal C with Ctrl+C.

---

## Evidence (one per pair)

| | Before | After |
|---|---|---|
| Banner (running Pods) | | after ConfigMap change: … / after restart: … |
| Record IDs | | |
| postgres-0 Pod UID | | |
| PVC UID and volume name | | |
| Failed reads during DB restart | – | |

**Explain:** why did the banner not change until the restart? Why did the records survive although the Pod was replaced?

**Question:** what did this experiment prove about persistence, and what did it **not** prove about backup or availability? What would happen if the PVC were deleted, or the node's disk failed?
