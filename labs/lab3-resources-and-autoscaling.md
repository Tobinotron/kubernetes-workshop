# Lab 3: Resources and horizontal autoscaling

**Time:** 35 minutes. **Roles:** swap driver and observer.

## Step 0: Terminals

This lab watches different things than Labs 1 and 2. In terminals B and C, stop what's running (**Ctrl+C**). If you need new terminals, run this in **each** one first:

```bash
cd ~/kubernetes-workshop
export KUBECONFIG=~/team-XX.kubeconfig
export NS=team-XX
```

> **On your own** (your own kind cluster): skip the `export KUBECONFIG` line, `cd` into your clone of the repo, and use `export NS=team-01`.

| Terminal | Role | Started in |
|---|---|---|
| **A: Commands** | Lab commands, plus `kubectl -n "$NS" top pods -l app=api` every 30 s for the evidence table | now |
| **B: Autoscaler** | `kubectl -n "$NS" get hpa api -w` | Step 2 |
| **C: Load** | `kubectl -n "$NS" logs -f job/loadgen` | Step 3 |

All commands below go in terminal A unless a step says otherwise.

Start from the known healthy release (v2, 2 replicas) and make sure the client is running:

```bash
kubectl -n "$NS" apply -f k8s/lab3/api.yaml
kubectl -n "$NS" rollout status deployment/api --timeout=90s
kubectl -n "$NS" get deploy client
```

---

## Step 1: Requests and limits

```bash
kubectl -n "$NS" get deploy api -o 'jsonpath={.spec.template.spec.containers[0].resources}{"\n"}'
kubectl -n "$NS" top pods
```

Answer before moving on:

- The API **requests** 100m CPU and 128Mi memory. Who uses this number, and when?
- The CPU **limit** is 500m. What happens to a container that wants more CPU?
- The memory **limit** is 256Mi. What happens to a container that uses more memory? (The instructor demonstrates this.)
- How much CPU does an idle API Pod use compared with its request?

<details>
<summary><b>On your own:</b> the memory-limit demo</summary>

Ask one API Pod to allocate 100 MB (fits under the 256Mi limit), then 300 MB (doesn't):

```bash
kubectl -n "$NS" exec deploy/client -- python cli.py get "/api/alloc?mb=100"
kubectl -n "$NS" exec deploy/client -- python cli.py get "/api/alloc?mb=300"
```

Predict first: what happens to the container during the second call? Compare the two answers, then look at the restarts:

```bash
kubectl -n "$NS" get pods -l app=api -o 'custom-columns=NAME:.metadata.name,RESTARTS:.status.containerStatuses[0].restartCount,LAST:.status.containerStatuses[0].lastState.terminated.reason,EXIT:.status.containerStatuses[0].lastState.terminated.exitCode'
```

Which Pod changed? What do `LAST` and `EXIT` say, and what do they mean? (The cheat sheet's "Requests and limits" helps.) Run the demo once only, and before Step 3: a restart disturbs the autoscaler's numbers.

</details>

## Step 2: Create the autoscaler

Read `k8s/lab3/hpa.yaml`, then apply it:

```bash
kubectl -n "$NS" apply -f k8s/lab3/hpa.yaml
kubectl -n "$NS" get hpa api
```

`<unknown>` in the TARGETS column for the first ~30 s is normal: the HPA is waiting for its first measurements. To see *why* in detail:

```bash
kubectl -n "$NS" describe hpa api
```

Now start watching the autoscaler in terminal B, and leave it running:

```bash
kubectl -n "$NS" get hpa api -w
```

**What is the 60% relative to?** Write down how many millicores of CPU per Pod that means.

## Step 3: Predict, then load

The load generator sends 5 requests/s, each burning ~30 ms of CPU, for 4 minutes. That is ~150m CPU of work, plus overhead.

**Predict:** with 2 Pods, what utilization will the HPA see? How many replicas will it choose? The HPA rule is:

```
desired replicas = ceil( current replicas × current utilization / target utilization )
```

Terminal A, start the load:

```bash
kubectl -n "$NS" apply -f k8s/lab3/loadgen.yaml
```

Terminal C, follow the load generator (latency and failures every 10 s):

```bash
kubectl -n "$NS" logs -f job/loadgen
```

Terminal A, every ~30 s, for the evidence table:

```bash
kubectl -n "$NS" top pods -l app=api
```

Terminal B shows utilization and replicas as they change. When the replica count changes, see *why* (Events at the bottom):

```bash
kubectl -n "$NS" describe hpa api
```

## Step 4: Stop the load and watch scale-down

The load stops by itself after 240 s (or stop it early: `kubectl -n "$NS" delete job loadgen`).

- How long after the load stopped did the replica count drop?
- This HPA declares a 60 s scale-down stabilization window; the default is 300 s. Why would the default be so much longer than the scale-up reaction?

## Step 5: Not enough Pods vs. not enough nodes

The instructor shows a Pod that requests more CPU than any node has. From the `describe` output:

<details>
<summary><b>On your own:</b> the Pod that doesn't fit (needs admin access)</summary>

`k8s/lab3/pending-example.yaml` is a single Pod named `too-big` that requests 64 CPUs:

```bash
kubectl -n "$NS" apply -f k8s/lab3/pending-example.yaml
kubectl -n "$NS" get pod too-big -o wide
kubectl -n "$NS" describe pod too-big | tail -5
```

What are its `STATUS` and `NODE`, and do they change if you wait? Read the `FailedScheduling` event, answer the questions below, then delete the Pod:

```bash
kubectl -n "$NS" delete pod too-big
```

</details>

- Which component reports the problem? What does the event say?
- Would an HPA with `maxReplicas: 40` help here? What would?
- What is the difference between the HPA and a cluster (node) autoscaler?

## Step 6: Clean up for the next lab

The `apply` goes back to a fixed 2 replicas:

```bash
kubectl -n "$NS" delete job loadgen --ignore-not-found
kubectl -n "$NS" delete hpa api
kubectl -n "$NS" apply -f k8s/lab3/api.yaml
kubectl -n "$NS" get deploy api
```

---

## Evidence (one per pair)

| Time | CPU utilization (HPA) | Replicas | Load p50 / p95 latency | Notes |
|---|---|---|---|---|
| baseline | | | – | |
| +30 s | | | | |
| +60 s | | | | |
| +90 s | | | | |
| … | | | | |
| load stopped | | | | |
| scaled down | | | | |

**Explain:** why did the replica count change when it did, and not immediately?

**Question:** why might adding replicas fail to improve response time? Think of a shared database, exhausted node capacity, connection limits, and work that does not use CPU.
