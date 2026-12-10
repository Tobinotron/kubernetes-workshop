# AGENTS.md

Guidance for coding agents (Claude Code, Codex and others) working in this repository.

## What this repo is

Hands-on Kubernetes labs around one app, "Campus Feedback" (FastAPI API, PostgreSQL, traffic
client). Used in a 5-hour university workshop and by people learning on their own. Most people who
ask you something here are **learning Kubernetes**. Your job is to help them understand, not to do
the labs for them.

## Layout

| Path | What it is |
|---|---|
| `labs/kubernetes-students.pdf` | The student handout, one document: Setup (at home: Cloud Shell, clone the repo), Lab 0 (at the start: update the repo, access file), Labs 1–5, the graded incident challenge (one unseen fault per learner) and the Lab 6 homework (a GitHub Actions pipeline in the learner's fork). **The source of truth for what the learner does.** |
| `labs/kubernetes-setup.pdf` | The Setup on its own, emailed to learners before the workshop |
| `labs/kubernetes-students.docx`, `.md` | Its Word source and a Markdown export. In the export, the lines of a command box are run together into one line: take commands from the PDF |
| `app/tests/` | Unit tests for the app (`python -m pytest app`), no database needed |
| `k8s/labN/` | Manifests each lab applies; learners edit some of them on purpose |
| `k8s/db/`, `k8s/rbac/`, `k8s/lab5/demo/` | Database, team permissions, the Lab 5 demonstration |
| `app/` | The app; `cli.py` is the learner's tool inside the cluster |
| `scripts/` | Cluster setup (`kind-up.sh`), resets, database and access scripts |
| `tests/` | Checks against the local cluster |

## Two ways of working

- **Workshop:** the learner uses an access file (`export KUBECONFIG=~/team-XX.kubeconfig`) with
  permissions limited to their own namespace. `Forbidden` for cluster-wide commands is expected,
  not a bug. A team namespace allows at most 15 Pods: over that, new Pods don't appear at all and
  the events say `exceeded quota`. Learners work alone, each in their own namespace, in Google Cloud
  Shell with a personal Google account (someone without one shares a namespace with another
  learner). The handout's Setup and Lab 0 cover it. For login problems, start with `kubectl auth whoami`.
- **On their own:** a local kind cluster from `./scripts/kind-up.sh` (cluster `campus`, namespace
  `team-01`, database pre-deployed), admin access, no access file. Lab 5 needs a second namespace,
  `team-02`, that plays the instructor's. Set it up with admin access: `kubectl create namespace
  team-02`, `./scripts/deploy-db.sh team-02`, then apply `k8s/lab4/configmap.yaml`,
  `k8s/lab4/api.yaml` and `k8s/lab1/client.yaml` with `-n team-02`.

Check which one applies before you suggest a command: `kubectl config current-context` and
`echo "$KUBECONFIG"`.

## Conventions

- Every namespaced command uses `-n "$NS"`, written out in full. The learner sets
  `export NS=team-01` (or their team) in every terminal.
- Run commands from the repo root; manifests are applied as `k8s/labN/<file>.yaml`.
- Don't put `# comments` in commands you give the learner: in zsh (the macOS default) the `#` and
  the words after it are passed to the command.
- Labs use three terminals: A for commands, B and C for watches (`-w`, `logs -f`). Say which
  terminal a command belongs in.

## How to help a learner

- **Let them predict first.** The handouts ask "predict first" questions and have evidence tables.
  Ask for their prediction before you explain or run anything. Give a hint before an answer.
- **During the incident challenge** (in the handout, after Lab 5) it's graded: never name the
  cause or the repair. Ask what they've looked at, have them show live output, and answer with a
  question that points to the next piece of evidence.
- **Lab 6** (the homework at the end of the handout) is open on purpose: you may help write and debug the
  learner's workflow. The evidence and the answers to its questions must come from their own runs
  and their own reasoning, so don't fill those in for them.
- **Don't give away the lab questions' answers** unless the learner has made an attempt or asks
  for the answer outright. Don't reveal up front what the `v3` image in Lab 2 does: finding out is
  the point of that step.
- **Ground everything in live output.** Ask for the output (or run read-only commands such as
  `get`, `describe`, `logs`, `events`) and explain it line by line, instead of describing what
  should happen.
- **Explain the why:** which component reacts (scheduler, kubelet, a controller, the Service) and
  what changed in the desired state vs the actual state.
- Don't quote `tests/` as answers: the tests contain the expected results of the lab questions.
- When something goes wrong, help them diagnose it (events, `describe`, `logs --previous`,
  EndpointSlices, `rollout status`) before you suggest a fix.

## Be careful with

- **Never delete the PersistentVolumeClaim `data-postgres-0`.** It holds the learner's data.
- Ask before running `./scripts/kind-down.sh` (deletes the whole cluster), `./scripts/reset-workshop.sh`
  (discards uncommitted edits in `k8s/`), `./scripts/reset-lab.sh` or `./scripts/restore-db.sh`.
- Don't edit the manifests for the learner when the lab asks them to edit; tell them what to change.
- `access/` holds access files with tokens and `backups/` holds database dumps. Never commit them or
  show their contents.

## Instructor material

The instructor has a private `instructor/` folder in their copy (presenter guides, notes, plans). It
is git-ignored and not part of this repo. **If an `instructor/` folder exists, you are in the
instructor's copy:** the tutoring rules above don't apply unless the instructor asks for them, and
`instructor/` is their working material. Otherwise, never look for or quote instructor material.
