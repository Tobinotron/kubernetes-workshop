# Lab 5: Separate network access from API permissions

**Time:** 30 minutes. **Roles:** swap driver and observer.

Two different questions, two different Kubernetes mechanisms:

- **Network:** which Pods may *connect* to which? → **NetworkPolicy**
- **API permissions:** who may *run which kubectl command*? → **RBAC** (Role, RoleBinding)

## Step 0: Terminals

If you need new terminals, run this in **each** one first. Your instructor tells you the name of the instructor namespace.

```bash
cd ~/kubernetes-workshop
export KUBECONFIG=~/team-XX.kubeconfig
export NS=team-XX
export INSTR=<instructor-namespace>
```

<details>
<summary><b>On your own:</b> a second namespace, and an access file like a student's</summary>

This lab needs a second namespace that plays the instructor's: `team-02`, with its own database, API and client. Open a **fourth terminal, D**, without `KUBECONFIG` (admin access), `cd` into your clone of the repo, and set it up once:

```bash
kubectl create namespace team-02
./scripts/deploy-db.sh team-02
kubectl -n team-02 apply -f k8s/lab4/configmap.yaml -f k8s/lab4/api.yaml -f k8s/lab1/client.yaml
kubectl -n team-02 rollout status deployment/api --timeout=90s
```

As admin, every `auth can-i` in Step 3 says `yes`. To see a student's permissions, create the same kind of access file the workshop uses (valid 12 h), also in terminal D:

```bash
./scripts/make-team-access.sh team-01
```

Then, in terminals A, B and C (from your clone of the repo):

```bash
export KUBECONFIG=$PWD/access/team-01.kubeconfig
export NS=team-01
export INSTR=team-02
```

Terminal D plays the instructor: the on-cue step in Step 2 and the demonstration in Step 4.

</details>

| Terminal | Role | Started in |
|---|---|---|
| **A: Commands** | All commands below, unless a step says otherwise | now |
| **B: Reads** | Reads through the API **and** the database once per second: must keep working | Step 2 |
| **C: Free** | For your own checks | – |

---

## Step 1: Who can reach the database now?

**Predict first:** the `client` Pod never needs the database. Can it connect to it anyway? Can it reach the *instructor's* database, in another namespace?

```bash
kubectl -n "$NS" exec deploy/client -- python cli.py tcp postgres 5432
kubectl -n "$NS" exec deploy/client -- python cli.py list
kubectl -n "$NS" exec deploy/client -- python cli.py tcp postgres.$INSTR 5432
kubectl -n "$NS" get networkpolicy
```

`cli.py tcp` opens a plain TCP connection and reports `OPEN` or `BLOCKED/FAILED`. `cli.py list` goes the normal way: client → API → database. Fill in the first column of the connectivity matrix below.

## Step 2: Allow only the API to reach the database

Read `k8s/lab5/db-networkpolicy.yaml`. Which Pods does it protect? Who may connect, on which port? Compare the `from` label with your Pods' labels:

```bash
kubectl -n "$NS" get pods --show-labels
```

**Predict:** after applying it, what will each of the three Step 1 commands print?

Terminal B, start reading once per second (leave it running):

```bash
kubectl -n "$NS" exec deploy/client -- python cli.py watch /api/feedback
```

Terminal A, apply the policy and look at it:

```bash
kubectl -n "$NS" apply -f k8s/lab5/db-networkpolicy.yaml
kubectl -n "$NS" describe networkpolicy db-allow-api
```

Retest (each `cli.py tcp` opens a fresh connection):

```bash
kubectl -n "$NS" exec deploy/client -- python cli.py tcp postgres 5432
kubectl -n "$NS" exec deploy/client -- python cli.py list
kubectl -n "$NS" exec deploy/client -- python cli.py tcp postgres.$INSTR 5432
```

Did terminal B show any errors while you applied the policy? A blocked connection takes about 3 seconds and says `timed out`. Why a timeout, not "refused"?

**On cue,** your instructor applies the same policy in the instructor namespace. Run the last command again. Fill in the matrix.

> **On your own:** in terminal D, `kubectl -n team-02 apply -f k8s/lab5/db-networkpolicy.yaml`, then rerun the last command in terminal A.

## Step 3: What may *you* do with kubectl?

Your access file belongs to a ServiceAccount called `student`. Who are you?

```bash
kubectl -n "$NS" auth whoami
```

**Predict each answer first (yes/no), then check:**

```bash
kubectl -n "$NS" auth can-i list pods
kubectl auth can-i list pods -n $INSTR
kubectl -n "$NS" auth can-i get secrets
kubectl -n "$NS" auth can-i delete persistentvolumeclaims
kubectl -n "$NS" auth can-i create networkpolicies
kubectl -n "$NS" auth can-i create pods
kubectl -n "$NS" auth can-i delete deployments
kubectl auth can-i list nodes
```

The full list, and where it comes from:

```bash
kubectl -n "$NS" auth can-i --list
kubectl -n "$NS" get role,rolebinding
kubectl -n "$NS" describe rolebinding student
kubectl -n "$NS" describe role student
```

Why may you delete a Deployment but not the database volume? Why may you create Deployments but not Pods directly?

## Step 4: Instructor demonstration

Your instructor shows two identities in the instructor namespace: one that may list Pods but not read Secrets, and one that may create Deployments but not read Secrets. Watch what the second one manages anyway.

<details>
<summary><b>On your own:</b> the demonstration (terminal D, admin access)</summary>

`--as` lets an admin act as another identity, to see what it may do. First, `viewer`: may list Pods, may not read Secrets.

```bash
kubectl -n team-02 apply -f k8s/lab5/demo/viewer.yaml
kubectl auth can-i list pods -n team-02 --as=system:serviceaccount:team-02:viewer
kubectl auth can-i get secrets -n team-02 --as=system:serviceaccount:team-02:viewer
kubectl get pods -n team-02 --as=system:serviceaccount:team-02:viewer
kubectl get secrets -n team-02 --as=system:serviceaccount:team-02:viewer
```

Then `deployer`: may create Deployments and read logs, may not read Secrets. Check that it really can't:

```bash
kubectl -n team-02 apply -f k8s/lab5/demo/deployer.yaml
kubectl auth can-i get secrets -n team-02 --as=system:serviceaccount:team-02:deployer
kubectl get secret db-credentials -n team-02 --as=system:serviceaccount:team-02:deployer
```

Before you go on: can `deployer` get the database password? Read `k8s/lab5/demo/secret-reader-deployment.yaml`, then let `deployer` start it and read its log:

```bash
kubectl -n team-02 apply -f k8s/lab5/demo/secret-reader-deployment.yaml --as=system:serviceaccount:team-02:deployer
kubectl -n team-02 rollout status deployment/secret-reader --timeout=60s --as=system:serviceaccount:team-02:deployer
kubectl -n team-02 logs deployment/secret-reader --as=system:serviceaccount:team-02:deployer
```

Clean up:

```bash
kubectl -n team-02 delete deployment secret-reader
kubectl -n team-02 delete -f k8s/lab5/demo/viewer.yaml -f k8s/lab5/demo/deployer.yaml
```

</details>

## Step 5: Clean up

Leave your policy in place unless your instructor says otherwise. Stop the reads in terminal B with **Ctrl+C**.

> **On your own:** if you used the student access file, switch terminals A, B and C back to admin access with `unset KUBECONFIG`. The reset scripts in the README need admin access.

---

## Evidence (one per pair)

**Connectivity matrix** (`OPEN` / `BLOCKED`, or ✓ / ✗ for `cli.py list`)

| Connection | Before any policy | After your policy | After the instructor's policy |
|---|---|---|---|
| your client → your database (`tcp postgres 5432`) | | | |
| your client → API → your database (`cli.py list`) | | | |
| your client → instructor's database (`tcp postgres.$INSTR 5432`) | | | |

**API permission matrix**

| Question (`kubectl auth can-i …`) | Predicted | Answer |
|---|---|---|
| list pods (own namespace) | | |
| list pods in the instructor namespace | | |
| get secrets | | |
| delete persistentvolumeclaims | | |
| create networkpolicies | | |
| create pods | | |
| delete deployments | | |
| list nodes | | |

**Explain in 2–3 sentences:** RBAC denied nothing in Step 2, and the NetworkPolicy changed nothing about your kubectl permissions. What does each one control?

**Question:** why can a team that can create arbitrary Pods (or Deployments) in its namespace generally not be isolated from that namespace's Secrets merely by denying direct Secret reads? Think about what you saw in Step 4.
