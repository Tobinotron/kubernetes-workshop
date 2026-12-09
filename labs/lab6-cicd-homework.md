# Lab 6 (homework): build a CI/CD pipeline

**Time:** about 2–3 hours, at home. **You need:** a GitHub account. No Google Cloud account, no
workshop cluster, nothing to pay.

In the workshop, you released new versions by hand: edit a manifest, `kubectl apply`, watch the
rollout. Here you build a **pipeline** that does it for every commit, and that refuses to release a
commit whose tests fail. How you build it is up to you. AI tools are allowed and expected; the
rules are at the end.

## The goal

Write a GitHub Actions workflow for Campus Feedback that meets these five criteria:

1. **A failing unit test stops the pipeline.** Nothing is built, pushed or deployed.
2. **The image is tagged with the commit** and pushed to a registry.
3. **The pipeline deploys to a Kubernetes cluster and waits for the rollout.** A rollout that
   doesn't finish makes the pipeline fail.
4. **A smoke test checks a real HTTP response** through the Service: the version the API reports,
   and one feedback record stored and read back. A Pod that is `Running` isn't proof.
5. **The running image can be traced back to the commit:** commit → image digest → the digest the
   Pod actually runs.

The cluster is a **kind** cluster that your pipeline creates inside GitHub's runner, like the one
in "Learning on your own" in the [README](../README.md). It exists only while the run lasts. A real
pipeline deploys to a cluster that keeps running; the commands are the same.

---

## Step 0: Your copy of the repo

1. On GitHub, **fork** this repository (button top right). Your pipeline runs in your fork.
2. Open the **Actions** tab of your fork. If GitHub asks, enable workflows for the fork.
3. Clone your fork (Cloud Shell or your laptop), replacing `<your-fork-link>`:

   ```bash
   git clone <your-fork-link> kubernetes-workshop
   cd kubernetes-workshop
   ```

Workflows live in `.github/workflows/` in the repo; that folder doesn't exist yet. You create it.

## Step 1: Run the unit tests yourself (optional)

The tests are in `app/tests/`. They need no database. You need **Python 3.10 to 3.13**: Python
3.14 doesn't work yet, because one of the app's libraries has no build for it. Check with
`python3 --version`. If it shows 3.14, use `python3.13` in the first line below instead (on macOS:
`brew install python@3.13`).

```bash
python3 -m venv .venv
.venv/bin/pip install -r app/requirements-dev.txt
.venv/bin/python -m pytest app
```

**✓** `8 passed`. Your pipeline runs the same command.

## Step 2: Build the pipeline

Work through the criteria in any order. Push often: every push runs the workflow, and the Actions
tab shows each job's log. Open a hint only when you're stuck.

<details>
<summary><b>Hint: the overall shape</b></summary>

Three jobs: `test`, then `build`, then `deploy`. A job runs after another one only if you say so
with `needs:`. If a job it needs fails, it's **skipped**. That is criterion 1.

The hints use `$NS` for the namespace, like the labs. Set it once for the whole workflow, in a
top-level `env:` block with `NS: team-01`.

</details>

<details>
<summary><b>Hint: the test job</b></summary>

`actions/checkout`, then `actions/setup-python` with Python `3.13` (the version in
`app/Dockerfile`), then install `app/requirements-dev.txt` and run `python -m pytest app`.

</details>

<details>
<summary><b>Hint: building and pushing the image (criterion 2)</b></summary>

- Registry: GitHub's own, `ghcr.io`. Log in with `docker/login-action`, user `${{ github.actor }}`,
  password `${{ secrets.GITHUB_TOKEN }}`. The job needs `permissions: packages: write`.
- Image name: `ghcr.io/<your-user>/campus-feedback`. Registry names must be **lowercase**, and your
  GitHub user name may not be.
- Tag: the commit, `${{ github.sha }}`.
- `docker/build-push-action` builds from `./app` and pushes. Pass the build argument
  `APP_VERSION=${{ github.sha }}`: then the API reports the commit as its version, which your
  smoke test can check.
- The action's output `digest` is the image digest (`sha256:...`). Pass it to the next job with
  job `outputs:`.

</details>

<details>
<summary><b>Hint: a cluster, and the database (criterion 3)</b></summary>

- `helm/kind-action` creates a kind cluster in the runner; `kubectl` then points at it.
- Create the namespace `team-01`, then deploy the database with the repo's own script:
  `./scripts/deploy-db.sh team-01` (it waits until `postgres-0` is ready).
- Deploy the API like Lab 4: `k8s/lab4/configmap.yaml` and `k8s/lab4/api.yaml`, but with **your**
  image instead of the workshop's. Deploy it **by digest**
  (`ghcr.io/<your-user>/campus-feedback@sha256:...`), not by tag: a digest can't be moved to
  another image later.
- Your package on `ghcr.io` is private, so the cluster needs credentials to pull it: an image pull
  secret (`kubectl -n "$NS" create secret docker-registry ...` with the run's token) that the
  Deployment uses. (Alternative: `kind load docker-image` copies the image straight into the
  cluster, but then the Pod's digest is not the registry's, and criterion 5 gets harder.)
- Wait with `kubectl -n "$NS" rollout status deployment/api --timeout=180s`. It exits with an error
  if the rollout doesn't finish, which fails the job.

</details>

<details>
<summary><b>Hint: the smoke test (criterion 4)</b></summary>

From **inside** the cluster, through the Service name `http://api`, as in the labs. The API image
contains `cli.py`, so one way is:

```bash
kubectl -n "$NS" exec deploy/api -- python cli.py info
kubectl -n "$NS" exec deploy/api -- python cli.py add "smoke test"
kubectl -n "$NS" exec deploy/api -- python cli.py list
```

Make the job **fail** if the version isn't the commit, or the record doesn't come back.

</details>

<details>
<summary><b>Hint: traceability (criterion 5)</b></summary>

Print the digest the running Pod uses:

```bash
kubectl -n "$NS" get pods -l app=api -o jsonpath='{.items[*].status.containerStatuses[0].imageID}'
```

Compare it with the `digest` output of the build. GitHub can show values on the run's summary page
(`$GITHUB_STEP_SUMMARY`), so you don't have to search the logs.

</details>

## Step 3: Prove the gate

Make a careless edit: in `app/main.py`, change the feedback limit `max_length=500` to
`max_length=50`. Commit and push it.

**Predict first:** which jobs run? Is a new image pushed?

Then look at the run: which job failed, which test, and what happened to `build` and `deploy`?
Check the packages page of your fork (your profile → **Packages**): is there an image for this
commit? Then undo the edit, push, and check that the run is green again.

## Step 4: Trace one release

Take your last green run and fill in the evidence table below: commit, image tag, image digest, the
Pod's `imageID`, and what the smoke test got back. Do they all point to the same thing?

## Step 5: Decide

The pipeline is green, the release is live, and then something goes wrong. For each case: would you
**roll back** (redeploy the previous digest), **fix forward** (a new commit through the pipeline),
or **stop** and do something else first? Why?

1. The new release stays unready. The rollout stalls, the old Pods still serve.
2. A bug in a new text field: the fix is one line, the tests for it are written, and no data has
   changed.
3. The new release changed the database: it renamed a column. The old version reads the old
   column name.

## Optional extensions

- **A release that is never ready.** Build one with the build argument
  `APP_FAULT=never-ready`. What does `rollout status` do, what does your pipeline do, and does
  Kubernetes roll back on its own?
- **A manual approval** before deploying: GitHub **environments** with required reviewers.
- **Logging in to a real cloud without a stored password:** read how GitHub's OpenID Connect
  tokens work with Google Cloud's Workload Identity Federation. Which secrets would your pipeline
  no longer need?

---

## Evidence

| | Your answer |
|---|---|
| Link to the red run (Step 3) | |
| Which job failed, which test, which jobs were skipped | |
| New image pushed for the red commit? How did you check? | |
| Link to the green run | |
| Commit ID | |
| Image tag | |
| Image digest (from the build) | |
| `imageID` of the running Pod | |
| Smoke test: version reported, record read back | |
| Step 5: your decisions and reasons (1, 2, 3) | |

**Questions**

- Where does CI end and Kubernetes take over? Name one thing your pipeline decides, and one thing
  only Kubernetes does.
- What does a green run prove, and what doesn't it prove?
- You redeploy the previous digest. What does that **not** undo?

## Rules

- Use any tools, AI included. But you must be able to explain **every line** of your workflow:
  what it does, and what happens if it fails.
- The evidence comes from **your own** runs, not from someone else's.
