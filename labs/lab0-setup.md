# Setup: before Lab 1

**Time:** 10 minutes before the workshop, 5 minutes at its start.

In the workshop you work on a shared Kubernetes cluster in Google Cloud. You need a terminal with
`kubectl` (the Kubernetes command-line tool), a copy of this repository, and the **access file**
for your team. You work in pairs; set up both of your computers, so you can swap who types.

There are two ways to get a terminal. **Use Path A if you can.**

| | Path A: Google Cloud Shell (recommended) | Path B: your own laptop |
|---|---|---|
| What it is | A Linux terminal in your browser, with `kubectl` and `git` already installed | Your own terminal, with `kubectl` and `git` you install |
| You need | A Google account | macOS, Linux, or Windows with Git Bash |
| Why | The same for everyone, nothing to install, no problems specific to your operating system | For when Cloud Shell doesn't work for you |

You don't get any rights in a Google Cloud project, and nothing costs you money: the cluster runs
in the instructor's project. Your access file is your only key to it.

---

## Before the workshop: check your path

Do this at home, so there's time to fix problems.

### Path A: Google Cloud Shell

1. Open <https://shell.cloud.google.com> and sign in with your Google account.
2. The first time, accept the terms of service. After a few seconds you get a terminal.
3. Check that the tools are there:

   ```bash
   kubectl version --client
   git --version
   ```

   Both print a version number. You're done; close the tab.

If you see a message that Cloud Shell or Google Cloud **isn't available for your account**, your
organization has switched it off. This is common with university accounts. Try a personal Google
account (e.g. Gmail) instead, or use Path B.

### Path B: your own laptop

Install `kubectl` and `git`:

| Your system | Install |
|---|---|
| macOS | `brew install kubectl` ([Homebrew](https://brew.sh)). `git` comes with macOS: run `git --version` and accept the offer to install the developer tools. |
| Windows | Install [Git for Windows](https://git-scm.com/download/win); it includes **Git Bash**. Then, in PowerShell: `winget install -e --id Kubernetes.kubectl`. |
| Linux | `kubectl`: follow [Install kubectl on Linux](https://kubernetes.io/docs/tasks/tools/install-kubectl-linux/). `git`: your package manager. |

**On Windows, use Git Bash for everything in the labs**, not PowerShell or the Command Prompt. The
labs use bash commands (`export`, `\` at the end of a line, `grep`) that don't work there. Open a
new Git Bash window after installing, so it finds `kubectl`.

Check, in your terminal (Git Bash on Windows):

```bash
kubectl version --client
git --version
```

`kubectl` should show `Client Version: v1.35` or newer. Older versions often work, but aren't
supported with this cluster.

> **On your own** (no workshop, your own cluster on your computer): skip this page and follow
> "Learning on your own: setup" in the [README](../README.md).

---

## At the start of the workshop

Your instructor gives you two things: the **link to this repository**, and by email an **access
file** `team-XX.kubeconfig` for your pair (`XX` is your team number). The file lets you work in
your team's namespace only, and it works for today only.

### 1. Get the repository

In your terminal (Cloud Shell, or Git Bash/Terminal on your laptop), clone it into your home
directory. The last word, `kubernetes-workshop`, names the folder; keep it, because the labs use
that name:

```bash
cd ~
git clone <link-from-your-instructor> kubernetes-workshop
```

### 2. Put the access file in your home directory

Download the file from the email.

- **Path A:** in Cloud Shell, open the **⋮** menu (top right of the terminal) → **Upload** and
  choose the file. It lands in your home directory.
- **Path B:** move it from your downloads folder into your home directory, for example:

  ```bash
  mv ~/Downloads/team-XX.kubeconfig ~/
  ```

Replace `team-XX` with your team, here and below. Check that it's there, with exactly that name:

```bash
ls ~/*.kubeconfig
```

If your browser renamed it (e.g. `team-03 (1).kubeconfig`), rename it:
`mv ~/"team-03 (1).kubeconfig" ~/team-03.kubeconfig`.

With the repository and the file in your home directory, every command in the labs is the same on
both paths.

### 3. Log in and check

These three lines are needed in **every** terminal you open for the labs (Lab 1 has you open three):

```bash
cd ~/kubernetes-workshop
export KUBECONFIG=~/team-XX.kubeconfig
export NS=team-XX
```

Then check who you are and what's there:

```bash
kubectl auth whoami
kubectl -n "$NS" get pods
```

`auth whoami` shows the username `system:serviceaccount:team-XX:student`: that's your pair's
identity in the cluster. `get pods` shows `postgres-0`, the database your instructor prepared for
your team. You're ready for [Lab 1](lab1-deploy-and-reconcile.md).

---

## If something goes wrong

| You see | Cause and fix |
|---|---|
| `The connection to the server localhost:8080 was refused` | This terminal doesn't use your access file. Run the `export KUBECONFIG=...` line again and check the file name with `ls ~/*.kubeconfig`. |
| `error: You must be logged in to the server (Unauthorized)` | The file is from another day, or was changed. Ask your instructor for a new one. |
| `Forbidden` for `get pods` in your namespace | `$NS` doesn't match your file. Check `echo "$NS"` against the team in the file name. |
| `Forbidden` for commands without `-n "$NS"`, like `kubectl get namespaces` | Expected: your access covers your team's namespace only. |
| `auth whoami` shows another name, and commands work that shouldn't | You're logged in to another cluster of your own (Path B). Run the `export KUBECONFIG=...` line in this terminal. |
| `export: command not found`, or `\` at the end of a line breaks the command | You're in PowerShell or the Command Prompt. Use Git Bash. |
| `kubectl: command not found` | Path B: open a new terminal after installing. On Windows, check that you're in Git Bash. |
| Cloud Shell says it isn't available for your account | Use a personal Google account, or Path B. |
