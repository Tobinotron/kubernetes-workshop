# Lab 2: Probes and rolling updates

**Time:** 35 minutes. **Roles:** swap driver and observer from Lab 1.

## Step 0: Terminals

Keep your three terminals from Lab 1. If you need new ones, open three and run this in **each** one:

```bash
cd ~/kubernetes-workshop
export KUBECONFIG=~/team-XX.kubeconfig
export NS=team-XX
```

> **On your own** (your own kind cluster): skip the `export KUBECONFIG` line, `cd` into your clone of the repo, and use `export NS=team-01`.

Terminal B, watch the API Pods (leave it running for the whole lab):

```bash
kubectl -n "$NS" get pods -l app=api -o wide -w --output-watch-events
```

Terminal C, watch what the client sees (leave it running for the whole lab):

```bash
kubectl -n "$NS" logs -f deploy/client | grep -A3 'last 10s'
```

The `versions:` line shows which version answered, and `failed` shows whether users noticed anything. Type all commands below in terminal A.

---

## Step 1: Add probes and a rollout strategy

**Predict first:** the image stays `v1`. Will anything happen to the Pods when you apply?

```bash
kubectl -n "$NS" diff -f k8s/lab2/api.yaml
kubectl -n "$NS" apply -f k8s/lab2/api.yaml
kubectl -n "$NS" rollout status deployment/api --timeout=90s
kubectl -n "$NS" get rs -l app=api
```

Read the diff: what is new? How many ReplicaSets are there now, and why? Watch terminal B during the rollout: how long does a new Pod stay `0/1`? When is an old Pod stopped? Check terminal C: did any requests fail?

Read the three probes and the `strategy` block in `k8s/lab2/api.yaml`. For each probe, write down what happens when it fails.

## Step 2: Break readiness for one Pod

Pick a Pod that is `Running` and not `Terminating`:

```bash
kubectl -n "$NS" get pods -l app=api
export POD=<api-pod-name>
kubectl -n "$NS" exec "$POD" -- touch /tmp/fail-readiness
```

Watch terminal B for a few seconds, then:

```bash
kubectl -n "$NS" get pods -l app=api
kubectl -n "$NS" get endpointslices -l kubernetes.io/service-name=api \
  -o 'jsonpath={range .items[*].endpoints[*]}{.targetRef.name} ready={.conditions.ready}{"\n"}{end}'
```

Look at the READY and RESTARTS columns, and at `ready=` for your Pod.

Which Pods does the client reach now (terminal C)? Restore readiness:

```bash
kubectl -n "$NS" exec "$POD" -- rm /tmp/fail-readiness
```

## Step 3: Break liveness for the same Pod

Record UID and restart count, then break liveness:

```bash
kubectl -n "$NS" get pod "$POD" -o 'jsonpath={.metadata.uid} restarts={.status.containerStatuses[0].restartCount}{"\n"}'
kubectl -n "$NS" exec "$POD" -- touch /tmp/fail-liveness
```

**Predict first:** how will this differ from Step 2?

Watch terminal B for about **30 seconds**: the `RESTARTS` column, and when the Pod is `1/1` again. Then:

```bash
kubectl -n "$NS" get pod "$POD" -o 'jsonpath={.metadata.uid} restarts={.status.containerStatuses[0].restartCount}{"\n"}'
kubectl -n "$NS" describe pod "$POD" | tail -15
```

The last lines of `describe` are the Pod's events. Compare with Lab 1: same Pod name? Same UID? Why did the Pod recover on its own, although you never deleted `/tmp/fail-liveness`?

## Step 4: The startup probe

The app needs 10 seconds to start (`STARTUP_DELAY_SECONDS`). Answer from the manifest:

- How long may the app take to start before Kubernetes gives up?
- What could happen to a slow-starting app with **only** a liveness probe?
- Why must the liveness probe **not** check the database? (Think: database restarts in Lab 4.)

## Step 5: Release v2 with a rolling update

Edit `k8s/lab2/api.yaml`: change the image tag (the end of the image line) from `v1` to `v2` and the `kubernetes.io/change-cause` annotation to `"v2 release"`. Only the image and the change-cause should show up in the `diff`.

```bash
kubectl -n "$NS" diff -f k8s/lab2/api.yaml
kubectl -n "$NS" apply -f k8s/lab2/api.yaml
time kubectl -n "$NS" rollout status deployment/api --timeout=90s
kubectl -n "$NS" rollout history deployment/api
```

From terminal C (the `versions:` lines), record how long both versions answered side by side, and how many requests failed. Compare with Step 1.

## Step 6: Release v3

Change the image tag from `v2` to `v3` and the change-cause to `"v3 release"`. Apply it and watch:

```bash
kubectl -n "$NS" apply -f k8s/lab2/api.yaml
kubectl -n "$NS" rollout status deployment/api --timeout=150s
```

Something is wrong. Diagnose it **before** you fix it:

```bash
kubectl -n "$NS" get pods -l app=api
kubectl -n "$NS" describe pod <new-pod-name> | tail -10
kubectl -n "$NS" logs <new-pod-name>
kubectl -n "$NS" get deploy api \
  -o 'jsonpath={range .status.conditions[*]}{.type}={.status} {.reason}{"\n"}{end}'
```

Do users notice anything? (Check the client.) Did Kubernetes roll back by itself?

Recover deliberately:

```bash
kubectl -n "$NS" rollout undo deployment/api
kubectl -n "$NS" rollout status deployment/api --timeout=90s
kubectl -n "$NS" rollout history deployment/api
```

What happened to the revision numbers?

**Last step:** your manifest still says `v3`. Set it back to `v2`, then confirm the live state and the file agree:

```bash
kubectl -n "$NS" diff -f k8s/lab2/api.yaml
```

The diff should show no image change.

---

## Evidence (one per pair)

| Observation | Readiness failure | Liveness failure |
|---|---|---|
| READY column | | |
| Restart count before → after | | |
| Pod UID unchanged? | | |
| Client still served by this Pod? | | |

| Release | Duration | Failed requests (client) | Final state |
|---|---|---|---|
| v1 → v2 | | | |
| v2 → v3 | | | |
| undo | | | |

**Question:** under which assumptions could a rolling update avoid visible failures? Consider spare capacity, readiness correctness, termination and open connections, and compatibility between versions. Does one successful run prove zero downtime?
