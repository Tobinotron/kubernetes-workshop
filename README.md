# Kubernetes Workshop: Campus Feedback

Hands-on Kubernetes labs around one small app, "Campus Feedback": an API, a PostgreSQL database and a
traffic client. You deploy it, break it on purpose and watch Kubernetes repair it, release new
versions, scale under load, keep data across restarts, and lock down network and API access.

Written for a 5-hour workshop at the University of Salzburg, and usable on your own afterwards.

## Two ways to use this repo

- **In the workshop:** you do the [Setup (PDF)](labs/kubernetes-setup.pdf) at home before the workshop.
  At the start, your instructor emails you an access file for your namespace and gives you the
  student handout in print. Everything you do is in the handout: Lab 0 connects you to the cluster,
  then Lab 1.
- **On your own:** run a small Kubernetes cluster on your own computer with
  [kind](https://kind.sigs.k8s.io/), set up as below, then follow your handout from the workshop.

## Workshop: setup

In the workshop, the cluster runs in Google Cloud and you reach it with an access file from your
instructor. You work in **Google Cloud Shell**: a Linux terminal in your browser, free with a
personal Google account (a university account won't work), with `kubectl` and `git` already
installed. Everyone gets the same environment, so there's nothing to install and no problems
specific to Windows, macOS or Linux.

Do the [Setup (PDF)](labs/kubernetes-setup.pdf) **before** the workshop: it checks Cloud Shell and
clones this repository there. It's also the first part of the student handout.

## Learning on your own: setup

You need Docker (e.g. Docker Desktop, running), `kubectl` and `kind`. On macOS:
`brew install kubectl kind`.

```bash
git clone <link-to-this-repo> kubernetes-workshop
cd kubernetes-workshop
./scripts/kind-up.sh
```

`kind-up.sh` creates a cluster called `campus` (one control-plane node and two workers), installs
metrics-server, builds the app's images and deploys the database into the namespace `team-01`.
The first run takes a few minutes. Check it:

```bash
export NS=team-01
kubectl -n "$NS" get pods
```

You should see `postgres-0` with `1/1 Running`. On your own cluster you have **admin access**: you
need no access file, and commands that need cluster-wide rights work too.

In every terminal you open for a lab, `cd` into the repo and run `export NS=team-01`.

**zsh (the macOS default):** copy commands without trailing `# comments`. zsh passes `#` to the
command as a normal word unless you run `setopt interactivecomments` first.

## The labs

All labs are in one document, the **student handout**. You get it in print at the workshop; it
isn't in this repo. Do the labs in order; each one starts where the previous one ended.

| Lab | Topic | Time |
|---|---|---|
| Setup | Workshop only, at home: Cloud Shell and the repository | 15 min |
| Lab 0 | Workshop only: connect to the cluster with your access file | 5 min |
| Lab 1 | Deploy and observe reconciliation: Deployments, Services, labels | 30 min |
| Lab 2 | Probes and rolling updates, recovering from a bad release | 35 min |
| Lab 3 | Resources and horizontal autoscaling | 35 min |
| Lab 4 | Configuration and persistent storage | 30 min |
| Lab 5 | Network access (NetworkPolicy) vs API permissions (RBAC) | 30 min |
| Incident challenge | Workshop only: find and repair one unseen fault | 35 min |
| Lab 6 (homework) | Build a CI/CD pipeline: GitHub Actions, a kind cluster in the runner, a GitHub account is all you need | 2–3 h |

## Starting over

The labs have you edit files in `k8s/`. "The start" means the last Git commit. Commit a change you
want to keep (`git commit -am "..."`). Run only the command you need:

See what you changed in the manifests:

```bash
git diff k8s/
```

Undo only your edits in `k8s/`:

```bash
./scripts/reset-workshop.sh --files-only
```

Undo the edits **and** reset the namespace to the start of Lab 1 (the database and its data are kept):

```bash
./scripts/reset-workshop.sh
```

Reset only the namespace, keep your edits:

```bash
NS=team-01 ./scripts/reset-lab.sh
```

Delete the whole local cluster (everything, including the database):

```bash
./scripts/kind-down.sh
```

If `kubectl` can't reach the cluster after a reboot, start Docker first.

## Learning with a coding agent

[AGENTS.md](AGENTS.md) tells coding agents (Claude Code, Codex and others read it automatically) how
this repo works and how to help: explain a step, help you read output, let you predict first, and
not hand you the answers to the lab questions. Try "Walk me through Lab 1, Step 2" or "Why is my
Pod `0/1 Running`?".

## What is here

| Path | Contents |
|---|---|
| `labs/` | The Setup you do at home (`kubernetes-setup.pdf`). The student handout (Setup, Labs 0–5, incident challenge and Lab 6 homework in one document) is given out in print at the workshop |
| `k8s/lab1/` … `k8s/lab5/` | The manifests each lab applies and edits |
| `k8s/db/` | PostgreSQL StatefulSet with its storage (deployed by `scripts/deploy-db.sh`) |
| `k8s/rbac/` | What a workshop team may do: Role `student`, node read access, Service rules |
| `k8s/lab5/demo/` | Identities for the Lab 5 demonstration |
| `app/` | The Campus Feedback API (Python/FastAPI), traffic client, load generator, `cli.py` helper |
| `scripts/` | Local cluster, GKE cluster (instructor), image builds, resets, database setup and backup, workshop access files |
| `tests/` | Checks against the local cluster (permissions, access files, backup/restore, labs replayed) |

The images: `campus-feedback:v1` (blue banner) and `v2` (green) are healthy releases. `v3` is used in
Lab 2: find out there what it does. Their full name is the workshop's Artifact Registry path
(`europe-west3-docker.pkg.dev/.../campus-feedback:v1`, set in `scripts/config.sh`). On your own
cluster, `kind-up.sh` builds them locally under that same name, so the manifests work unchanged. Every image also contains `client.py` (traffic), `loadgen.py`
(Lab 3 load) and `cli.py` (talk to the API from inside the cluster:
`kubectl -n "$NS" exec deploy/client -- python cli.py`).

After changing the app code, run `./scripts/kind-up.sh` again (it reuses the cluster), then
`kubectl -n "$NS" rollout restart deployment/api`.

## Running the workshop yourself

Each team works in its own namespace with a short-lived access file instead of admin access. With
admin access, one step at a time:

Another team namespace, with its database:

```bash
NS=team-02 ./scripts/kind-up.sh
```

A database per team, each with its own random password (an existing one is kept), and a backup per
team in `backups/`:

```bash
./scripts/deploy-db.sh team-01 team-02
./scripts/backup-db.sh team-01 team-02
```

An access file per team, `access/<namespace>.kubeconfig`, valid 12 hours, to send to each team:

```bash
./scripts/make-team-access.sh team-01 team-02
```

After the workshop, end all access (the access files stop working):

```bash
./scripts/make-team-access.sh team-01 team-02 --revoke
```

`scripts/restore-db.sh` restores a backup. `access/` and `backups/` are git-ignored: never commit them.

Run the checks (local cluster; `team-02` plays the instructor namespace):

```bash
bash tests/check-repo-layout.sh
bash tests/test-student-role.sh && bash tests/test-team-access.sh && bash tests/test-backup-restore.sh
./scripts/make-team-access.sh team-01 && bash tests/replay-labs-1-4.sh && bash tests/test-lab5.sh
```
