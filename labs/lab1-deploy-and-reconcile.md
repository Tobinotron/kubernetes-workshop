# Lab 1: Deploy and observe reconciliation

**Time:** 30 minutes. **Roles:** one driver types, one observer records evidence. Swap after the lab.

## Step 0: Set up three terminals

In this lab you break things and watch Kubernetes repair them **live**. For that you need three terminals side by side. In VS Code, press **Cmd+\\** (Ctrl+\\ on Windows/Linux) twice in the terminal panel. In Cloud Shell, open two more tabs.

| Terminal | Role | Used from |
|---|---|---|
| **A: Commands** | The driver types the lab commands here | Step 1 |
| **B: Pods** | Watches API Pods appear and disappear | Step 1 |
| **C: Traffic** | Shows what a client sees | Step 2 |

**The files.** Your instructor gives you the link to this repository. Clone it once, in your home directory in Cloud Shell:

```bash
cd ~
git clone <link-from-your-instructor>
```

**Your access file.** Your instructor emailed your pair a file `team-XX.kubeconfig`. It lets you work in your team's namespace, and it's valid for today only. Download it, then in Cloud Shell open the **⋮** menu → **Upload** and choose the file; it lands in your home directory. Both of you do this in your own Cloud Shell.

Run this in **each** of the three terminals (every terminal is a separate shell, and every command below uses `$KUBECONFIG` and `$NS`). Replace `team-XX` with your assigned namespace:

```bash
cd ~/kubernetes-workshop
export KUBECONFIG=~/team-XX.kubeconfig
export NS=team-XX
```

> **On your own** (your own kind cluster, set up as in the [README](../README.md)): no access file. In each terminal, `cd` into your clone of the repo and run only `export NS=team-01`. Everything else works the same; where a step says "your instructor shows", the handout has an **On your own** box with the commands.

Check in terminal A:

```bash
kubectl -n "$NS" auth can-i list pods
kubectl -n "$NS" get pods
```

The first command should print `yes` (you're logged in), the second should show `postgres-0`, the pre-deployed database. If you see `Unauthorized` or a question for a password, check the `export KUBECONFIG=...` line and the file name.

> `-w` (watch) and `-f` (follow) keep running until you press **Ctrl+C**. That only stops the view, not anything in the cluster. The observer keeps an eye on terminals B and C and calls out what changes.

---

## Step 1: Deploy the API and its Service

Terminal B, start watching (no Pods yet, so it starts empty, and that's expected):

```bash
kubectl -n "$NS" get pods -l app=api -o wide -w --output-watch-events
```

The `EVENT` column says whether a Pod was `ADDED`, `MODIFIED` or `DELETED`.

Terminal A:

```bash
kubectl -n "$NS" apply -f k8s/lab1/api.yaml
kubectl -n "$NS" get deploy,rs,pods,svc -o wide
```

**Predict first:** how many Pods? How many ReplicaSets? On which nodes?

Who owns what? Follow the owner references from a Pod upward:

```bash
kubectl -n "$NS" get pods -l app=api \
  -o 'custom-columns=POD:.metadata.name,OWNER-KIND:.metadata.ownerReferences[0].kind,OWNER:.metadata.ownerReferences[0].name'
kubectl -n "$NS" get rs -l app=api \
  -o 'custom-columns=RS:.metadata.name,OWNER:.metadata.ownerReferences[0].name'
```

How does the Service find its Pods? Compare the Service selector with the Pod labels, then look at the resulting endpoints:

```bash
kubectl -n "$NS" describe svc api | grep -E 'Selector|Endpoints'
kubectl -n "$NS" get pods --show-labels
kubectl -n "$NS" get endpointslices -l kubernetes.io/service-name=api
```

## Step 2: Send traffic through the Service

The client sends a request to `http://api` (the Service DNS name) every 0.5 s, each on a new connection. Every 10 s it prints a summary.

Terminal A:

```bash
kubectl -n "$NS" apply -f k8s/lab1/client.yaml
```

Terminal C, follow the client's output and leave it running for the rest of the lab:

```bash
kubectl -n "$NS" logs -f deploy/client
```

Record which Pods served requests in two consecutive summary lines. The split is not perfectly even. Why not?

> Too much output? Restart terminal C with only the summaries:
> `kubectl -n "$NS" logs -f deploy/client | grep -A3 'last 10s'`

## Step 3: Delete a Pod

Keep watching terminals B and C while you do this.

**Predict first:** how many API Pods will there be 10 seconds after the delete?

In terminal A, record identities, delete **one** API Pod, and record again:

```bash
kubectl -n "$NS" get pods -l app=api \
  -o 'custom-columns=NAME:.metadata.name,UID:.metadata.uid,NODE:.spec.nodeName,IP:.status.podIP'
kubectl -n "$NS" delete pod <one-api-pod-name>
kubectl -n "$NS" get pods -l app=api \
  -o 'custom-columns=NAME:.metadata.name,UID:.metadata.uid,NODE:.spec.nodeName,IP:.status.podIP'
kubectl -n "$NS" get endpointslices -l kubernetes.io/service-name=api
```

Look at terminal B: in which order did the old Pod and the new Pod change status? Did the new Pod start before the old one was gone?

Look at terminal C: did requests keep succeeding? Did the name `http://api` change?

## Step 4: Change the desired state

Edit `k8s/lab1/api.yaml`: change `replicas: 2` to `replicas: 3`. Then preview what will change (`diff`), apply it, and look:

```bash
kubectl -n "$NS" diff -f k8s/lab1/api.yaml
kubectl -n "$NS" apply -f k8s/lab1/api.yaml
kubectl -n "$NS" get rs,pods -l app=api
```

Watch terminal B while you apply: how many Pods are `ADDED`? Is there a new ReplicaSet?

Now delete a Pod again. How many Pods are there a few seconds later? Why does deleting a managed Pod not reduce the count permanently?

## Optional: look at the app in a browser

Your instructor may show this on the projector instead.

```bash
kubectl -n "$NS" port-forward svc/api 8080:80
```

Then open http://localhost:8080 (in Cloud Shell: **Web preview** on port 8080).

Add a feedback record. Note: port-forward connects you to **one selected Pod**. It is a debugging tunnel, not the Service's load-balancing path. Use the client for traffic experiments.

---

## Evidence (one per pair)

| | Before | After |
|---|---|---|
| API Pod names and UIDs | | |
| EndpointSlice addresses | | |
| Client errors during deletion (from summary) | | |

**Explain in 2–3 sentences:** which controller created the replacement Pod, and how did it decide to?

**Question:** why is a *restarted container* different from a *replacement Pod*? (Hint: compare name, UID and IP. Lab 2 shows the other case.)
