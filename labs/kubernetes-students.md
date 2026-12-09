Kubernetes Workshop · Lab 0

Setup

Before Lab 1

Time: 10 minutes before the workshop, 5 minutes at its start.

In the workshop you work on a shared Kubernetes cluster in Google Cloud. You need a terminal with kubectl (the Kubernetes command-line tool), a copy of this repository, and the **access file** for your team. You work in pairs; set up both of your computers, so you can swap who types.

There are two ways to get a terminal. **Use Path A if you can.**

|  | Path A: Google Cloud Shell (recommended) | Path B: your own laptop |
| --- | --- | --- |
| What it is | A Linux terminal in your browser, with kubectl and git already installed | Your own terminal, with kubectl and git you install |
| You need | A Google account | macOS, Linux, or Windows with Git Bash |
| Why | The same for everyone, nothing to install, no problems specific to your operating system | For when Cloud Shell doesn't work for you |
You don't get any rights in a Google Cloud project, and nothing costs you money: the cluster runs in the instructor's project. Your access file is your only key to it.

Before the workshop: check your path

Do this at home, so there's time to fix problems.

Path A: Google Cloud Shell

Open https://shell.cloud.google.com and sign in with your Google account.

The first time, accept the terms of service. After a few seconds you get a terminal.

Check that the tools are there:

| kubectl version --clientgit --version |
| --- |
Both print a version number. You're done; close the tab.

If you see a message that Cloud Shell or Google Cloud **isn't available for your account**, your organization has switched it off. This is common with university accounts. Try a personal Google account (e.g. Gmail) instead, or use Path B.

Path B: your own laptop

Install kubectl and git:

| Your system | Install |
| --- | --- |
| macOS | brew install kubectl (Homebrew). git comes with macOS: run git --version and accept the offer to install the developer tools. |
| Windows | Install Git for Windows; it includes **Git Bash**. Then, in PowerShell: winget install -e --id Kubernetes.kubectl. |
| Linux | kubectl: follow “Install kubectl on Linux”. git: your package manager. |
**On Windows, use Git Bash for everything in the labs**, not PowerShell or the Command Prompt. The labs use bash commands (export, \ at the end of a line, grep) that don't work there. Open a new Git Bash window after installing, so it finds kubectl.

Check, in your terminal (Git Bash on Windows):

| kubectl version --clientgit --version |
| --- |
kubectl should show Client Version: v1.35 or newer. Older versions often work, but aren't supported with this cluster.

At the start of the workshop

Your instructor gives you two things: the **link to this repository**, and by email an **access file** team-XX.kubeconfig for your pair (XX is your team number). The file lets you work in your team's namespace only, and it works for today only.

1. Get the repository

In your terminal (Cloud Shell, or Git Bash/Terminal on your laptop), clone it into your home directory:

| cd ~git clone https://github.com/Tobinotron/kubernetes-workshop |
| --- |
2. Put the access file in your home directory

Download the file from the email.

**Path A:** in Cloud Shell, open the ⋮ menu (top right of the terminal) → **Upload** and choose the file. It lands in your home directory.

**Path B:** move it from your downloads folder into your home directory, for example:

| mv ~/Downloads/**team-XX**.kubeconfig ~/ |
| --- |
Replace team-XX with your team, here and below. Check that it's there, with exactly that name:

| ls ~/*.kubeconfig |
| --- |
If your browser renamed it (e.g. team-03 (1).kubeconfig), rename it: mv ~/"team-03 (1).kubeconfig" ~/team-03.kubeconfig.

With the repository and the file in your home directory, every command in the labs is the same on both paths.

3. Log in and check

These three lines are needed in **every** terminal you open for the labs (Lab 1 has you open three):

| cd ~/kubernetes-workshopexport KUBECONFIG=~/**team-XX**.kubeconfigexport NS=**team-XX** |
| --- |
Then check who you are and what's there:

| kubectl auth whoamikubectl -n "$NS" get pods |
| --- |
auth whoami shows the username system:serviceaccount:team-XX:student: that's your pair's identity in the cluster. get pods shows postgres-0, the database your instructor prepared for your team. You're ready for **Lab 1**.

If something goes wrong

| You see | Cause and fix |
| --- | --- |
| The connection to the server localhost:8080 was refused | This terminal doesn't use your access file. Run the export KUBECONFIG=... line again and check the file name with ls ~/*.kubeconfig. |
| error: You must be logged in to the server (Unauthorized) | The file is from another day, or was changed. Ask your instructor for a new one. |
| Forbidden for get pods in your namespace | $NS doesn't match your file. Check echo "$NS" against the team in the file name. |
| Forbidden for commands without -n "$NS", like kubectl get namespaces | Expected: your access covers your team's namespace only. |
| auth whoami shows another name, and commands work that shouldn't | You're logged in to another cluster of your own (Path B). Run the export KUBECONFIG=... line in this terminal. |
| export: command not found, or \ at the end of a line breaks the command | You're in PowerShell or the Command Prompt. Use Git Bash. |
| kubectl: command not found | Path B: open a new terminal after installing. On Windows, check that you're in Git Bash. |
| Cloud Shell says it isn't available for your account | Use a personal Google account, or Path B. |
Kubernetes Workshop · Lab 1

Deploy and observe reconciliation

Time: 30 minutes.   Roles: one driver types, one observer records evidence. Swap after the lab.

 STEP 0   Set up three terminals

In this lab you break things and watch Kubernetes repair them **live**. For that you need three terminals side by side. In VS Code, press **Cmd+\** (Ctrl+\ on Windows/Linux) twice in the terminal panel. In Cloud Shell, open two more tabs.

| Terminal | Role | Used from |
| --- | --- | --- |
| A: Commands | The driver types the lab commands here | Step 1 |
| B: Pods | Watches API Pods appear and disappear | Step 1 |
| C: Traffic | Shows what a client sees | Step 2 |
**First, do the Setup (Lab 0)**: the repository cloned and your access file team-XX.kubeconfig in your home directory, in Cloud Shell or on your laptop.

Run this in **each** of the three terminals (every terminal is a separate shell, and every command below uses $KUBECONFIG and $NS). Replace team-XX with your assigned namespace:

| cd ~/kubernetes-workshopexport KUBECONFIG=~/**team-XX**.kubeconfigexport NS=**team-XX** |
| --- |
Check in terminal A:

 TERMINAL A 

| kubectl -n "$NS" auth can-i list podskubectl -n "$NS" get pods |
| --- |
The first command should print yes (you're logged in), the second should show postgres-0, the pre-deployed database. If not, see "If something goes wrong" in the **Setup (Lab 0)**.

-w (watch) and -f (follow) keep running until you press **Ctrl+C**. That only stops the view, not anything in the cluster. The observer keeps an eye on terminals B and C and calls out what changes.

 STEP 1   Deploy the API and its Service

Terminal B, start watching (no Pods yet, so it starts empty, and that's expected):

 TERMINAL B 

| kubectl -n "$NS" get pods -l app=api -o wide -w --output-watch-events |
| --- |
The EVENT column says whether a Pod was ADDED, MODIFIED or DELETED.

|  PREDICT FIRST:   how many Pods? How many ReplicaSets? On which nodes?My prediction |
| --- |
 TERMINAL A 

| kubectl -n "$NS" apply -f k8s/lab1/api.yamlkubectl -n "$NS" get deploy,rs,pods,svc -o wide |
| --- |
Who owns what? Follow the owner references from a Pod upward:

| kubectl -n "$NS" get pods -l app=api \  -o 'custom-columns=POD:.metadata.name,OWNER-KIND:.metadata.ownerReferences[0].kind,OWNER:.metadata.ownerReferences[0].name'kubectl -n "$NS" get rs -l app=api \  -o 'custom-columns=RS:.metadata.name,OWNER:.metadata.ownerReferences[0].name' |
| --- |
How does the Service find its Pods? Compare the Service selector with the Pod labels, then look at the resulting endpoints:

| kubectl -n "$NS" describe svc api | grep -E 'Selector|Endpoints'kubectl -n "$NS" get pods --show-labelskubectl -n "$NS" get endpointslices -l kubernetes.io/service-name=api |
| --- |
 STEP 2   Send traffic through the Service

The client sends a request to http://api (the Service DNS name) every 0.5 s, each on a new connection. Every 10 s it prints a summary.

 TERMINAL A 

| kubectl -n "$NS" apply -f k8s/lab1/client.yaml |
| --- |
Terminal C, follow the client's output and leave it running for the rest of the lab:

 TERMINAL C 

| kubectl -n "$NS" logs -f deploy/client |
| --- |
Record which Pods served requests in two consecutive summary lines. The split is not perfectly even. Why not?

Too much output? Restart terminal C with only the summaries: kubectl -n "$NS" logs -f deploy/client | grep -A3 'last 10s'

 STEP 3   Delete a Pod

Keep watching terminals B and C while you do this.

|  PREDICT FIRST:   how many API Pods will there be 10 seconds after the delete?My prediction |
| --- |
In terminal A, record identities, delete **one** API Pod, and record again:

 TERMINAL A 

| kubectl -n "$NS" get pods -l app=api \  -o 'custom-columns=NAME:.metadata.name,UID:.metadata.uid,NODE:.spec.nodeName,IP:.status.podIP'kubectl -n "$NS" delete pod **<one-api-pod-name>**kubectl -n "$NS" get pods -l app=api \  -o 'custom-columns=NAME:.metadata.name,UID:.metadata.uid,NODE:.spec.nodeName,IP:.status.podIP'kubectl -n "$NS" get endpointslices -l kubernetes.io/service-name=api |
| --- |
Look at terminal B: in which order did the old Pod and the new Pod change status? Did the new Pod start before the old one was gone?

Look at terminal C: did requests keep succeeding? Did the name http://api change?

 STEP 4   Change the desired state

Edit k8s/lab1/api.yaml: change replicas: 2 to replicas: 3. Then preview what will change (diff), apply it, and look:

| kubectl -n "$NS" diff -f k8s/lab1/api.yamlkubectl -n "$NS" apply -f k8s/lab1/api.yamlkubectl -n "$NS" get rs,pods -l app=api |
| --- |
Watch terminal B while you apply: how many Pods are ADDED? Is there a new ReplicaSet?

Now delete a Pod again. How many Pods are there a few seconds later? Why does deleting a managed Pod not reduce the count permanently?

 OPTIONAL   Look at the app in a browser

Your instructor may show this on the projector instead.

| kubectl -n "$NS" port-forward svc/api 8080:80 |
| --- |
Then open http://localhost:8080 (in Cloud Shell: **Web preview → Preview on port 8080**).

Add a feedback record. Note: port-forward connects you to **one selected Pod**. It is a debugging tunnel, not the Service's load-balancing path. Use the client for traffic experiments.

Evidence (one per pair)

Team  	   Names  	

|  | Before | After |
| --- | --- | --- |
| API Pod names and UIDs |  |  |
| EndpointSlice addresses |  |  |
| Client errors during deletion (from summary) |  |  |


|  EXPLAIN IN 2–3 SENTENCES:   which controller created the replacement Pod, and how did it decide to? |
| --- |


|  QUESTION:   the *replacement Pod* has a new name, UID and IP. Which of these would you expect to stay the same if only the container inside the Pod restarted, and why? (You check your answer in Lab 2.) |
| --- |
Kubernetes Workshop · Lab 2

Probes and rolling updates

Time: 35 minutes.   Roles: swap driver and observer from Lab 1.

 STEP 0   Terminals

Keep your three terminals from Lab 1. If you need new ones, open three and run this in **each** one:

| cd ~/kubernetes-workshopexport KUBECONFIG=~/**team-XX**.kubeconfigexport NS=**team-XX** |
| --- |
Terminal B, watch the API Pods (leave it running for the whole lab):

 TERMINAL B 

| kubectl -n "$NS" get pods -l app=api -o wide -w --output-watch-events |
| --- |
Terminal C, watch what the client sees (leave it running for the whole lab):

 TERMINAL C 

| kubectl -n "$NS" logs -f deploy/client | grep -A3 'last 10s' |
| --- |
The versions: line shows which version answered, and failed shows whether users noticed anything. Type all commands below in terminal A.

 STEP 1   Add probes and a rollout strategy

|  PREDICT FIRST:   the image stays v1. Will anything happen to the Pods when you apply?My prediction |
| --- |


| kubectl -n "$NS" diff -f k8s/lab2/api.yamlkubectl -n "$NS" apply -f k8s/lab2/api.yamlkubectl -n "$NS" rollout status deployment/api --timeout=90skubectl -n "$NS" get rs -l app=api |
| --- |
Read the diff: what is new? How many ReplicaSets are there now, and why? Watch terminal B during the rollout: how long does a new Pod stay 0/1? When is an old Pod stopped? Check terminal C: did any requests fail?

Read the three probes and the strategy block in k8s/lab2/api.yaml. For each probe, write down what happens when it fails.

 STEP 2   Break readiness for one Pod

Pick a Pod that is Running and not Terminating:

| kubectl -n "$NS" get pods -l app=apiexport POD=**<api-pod-name>**kubectl -n "$NS" exec "$POD" -- touch /tmp/fail-readiness |
| --- |
Watch terminal B for a few seconds, then:

| kubectl -n "$NS" get pods -l app=apikubectl -n "$NS" get endpointslices -l kubernetes.io/service-name=api \  -o 'jsonpath={range .items[*].endpoints[*]}{.targetRef.name} ready={.conditions.ready}{"\n"}{end}' |
| --- |
Look at the READY and RESTARTS columns, and at ready= for your Pod.

Which Pods does the client reach now (terminal C)? Restore readiness:

| kubectl -n "$NS" exec "$POD" -- rm /tmp/fail-readiness |
| --- |
 STEP 3   Break liveness for the same Pod

Record UID and restart count, then break liveness:

| kubectl -n "$NS" get pod "$POD" -o 'jsonpath={.metadata.uid} restarts={.status.containerStatuses[0].restartCount}{"\n"}'kubectl -n "$NS" exec "$POD" -- touch /tmp/fail-liveness |
| --- |


|  PREDICT FIRST:   how will this differ from Step 2?My prediction |
| --- |
Watch terminal B for about **30 seconds**: the RESTARTS column, and when the Pod is 1/1 again. Then:

| kubectl -n "$NS" get pod "$POD" -o 'jsonpath={.metadata.uid} restarts={.status.containerStatuses[0].restartCount}{"\n"}'kubectl -n "$NS" describe pod "$POD" | tail -15 |
| --- |
The last lines of describe are the Pod's events. Compare with Lab 1: same Pod name? Same UID? Why did the Pod recover on its own, although you never deleted /tmp/fail-liveness?

 STEP 4   The startup probe

The app needs 10 seconds to start (STARTUP_DELAY_SECONDS). Answer from the manifest:

How long may the app take to start before Kubernetes gives up?

What could happen to a slow-starting app with **only** a liveness probe?

Why must the liveness probe **not** check the database? (Think: database restarts in Lab 4.)

 STEP 5   Release v2 with a rolling update

Edit k8s/lab2/api.yaml: change the image tag (the end of the image line) from v1 to v2 and the kubernetes.io/change-cause annotation to "v2 release". Only the image and the change-cause should show up in the diff.

| kubectl -n "$NS" diff -f k8s/lab2/api.yamlkubectl -n "$NS" apply -f k8s/lab2/api.yamltime kubectl -n "$NS" rollout status deployment/api --timeout=90skubectl -n "$NS" rollout history deployment/api |
| --- |
From terminal C (the versions: lines), record how long both versions answered side by side, and how many requests failed. Compare with Step 1.

 STEP 6   Release v3

Change the image tag from v2 to v3 and the change-cause to "v3 release". Apply it and watch:

| kubectl -n "$NS" apply -f k8s/lab2/api.yamlkubectl -n "$NS" rollout status deployment/api --timeout=150s |
| --- |
Something is wrong. Diagnose it **before** you fix it:

| kubectl -n "$NS" get pods -l app=apikubectl -n "$NS" describe pod **<new-pod-name>** | tail -10kubectl -n "$NS" logs **<new-pod-name>**kubectl -n "$NS" get deploy api \  -o 'jsonpath={range .status.conditions[*]}{.type}={.status} {.reason}{"\n"}{end}' |
| --- |
Do users notice anything? (Check the client.) Did Kubernetes roll back by itself?

Recover deliberately:

| kubectl -n "$NS" rollout undo deployment/apikubectl -n "$NS" rollout status deployment/api --timeout=90skubectl -n "$NS" rollout history deployment/api |
| --- |
What happened to the revision numbers?

**Last step:** your manifest still says v3. Set the image back to v2 and the change-cause back to “v2 release”, then confirm the live state and the file agree:

| kubectl -n "$NS" diff -f k8s/lab2/api.yaml |
| --- |
The diff should show no change to the image or the change-cause.

Evidence (one per pair)

Team  	   Names  	

| Observation | Readiness failure | Liveness failure |
| --- | --- | --- |
| READY column |  |  |
| Restart count before → after |  |  |
| Pod UID unchanged? |  |  |
| Client still served by this Pod? |  |  |


| Release | Duration | Failed requests (client) | Final state |
| --- | --- | --- | --- |
| v1 → v2 |  |  |  |
| v2 → v3 |  |  |  |
| undo |  |  |  |


|  QUESTION:   under which assumptions could a rolling update avoid visible failures? Consider spare capacity, readiness correctness, termination and open connections, and compatibility between versions. Does one successful run prove zero downtime? |
| --- |
Kubernetes Workshop · Lab 3

Resources and horizontal autoscaling

Time: 35 minutes.   Roles: swap driver and observer.

 STEP 0   Terminals

This lab watches different things than Labs 1 and 2. In terminals B and C, stop what's running (**Ctrl+C**). If you need new terminals, run this in **each** one first:

| cd ~/kubernetes-workshopexport KUBECONFIG=~/**team-XX**.kubeconfigexport NS=**team-XX** |
| --- |


| Terminal | Role | Started in |
| --- | --- | --- |
| A: Commands | Lab commands, plus kubectl -n "$NS" top pods -l app=api every 30 s for the evidence table | now |
| B: Autoscaler | kubectl -n "$NS" get hpa api -w | Step 2 |
| C: Load | kubectl -n "$NS" logs -f job/loadgen | Step 3 |
All commands below go in terminal A unless a step says otherwise.

Start from the known healthy release (v2, 2 replicas) and make sure the client is running:

| kubectl -n "$NS" apply -f k8s/lab3/api.yamlkubectl -n "$NS" rollout status deployment/api --timeout=90skubectl -n "$NS" get deploy client |
| --- |
 STEP 1   Requests and limits

| kubectl -n "$NS" get deploy api -o 'jsonpath={.spec.template.spec.containers[0].resources}{"\n"}'kubectl -n "$NS" top pods |
| --- |
Answer before moving on:

The API **requests** 100m CPU and 128Mi memory. Who uses this number, and when?

The CPU **limit** is 500m. What happens to a container that wants more CPU?

The memory **limit** is 256Mi. What happens to a container that uses more memory? (You test this in Step 5.)

How much CPU does an idle API Pod use compared with its request?

 STEP 2   Create the autoscaler

Read k8s/lab3/hpa.yaml, then apply it:

| kubectl -n "$NS" apply -f k8s/lab3/hpa.yamlkubectl -n "$NS" get hpa api |
| --- |
<unknown> in the TARGETS column for the first ~30 s is normal: the HPA is waiting for its first measurements. To see *why* in detail:

| kubectl -n "$NS" describe hpa api |
| --- |
Now start watching the autoscaler in terminal B, and leave it running:

 TERMINAL B 

| kubectl -n "$NS" get hpa api -w |
| --- |
**What is the 60% relative to?** Write down how many millicores of CPU per Pod that means.

 STEP 3   Predict, then load

The load generator sends 5 requests/s, each burning ~30 ms of CPU, for 4 minutes. That is ~150m CPU of work, plus overhead.

|  PREDICT:   with 2 Pods, what utilization will the HPA see? How many replicas will it choose? The HPA rule is:

| desired replicas = ceil( current replicas × current utilization / target utilization ) |
| --- |
My prediction

 |
| --- |
Terminal A, start the load:

 TERMINAL A 

| kubectl -n "$NS" apply -f k8s/lab3/loadgen.yaml |
| --- |
Terminal C, follow the load generator (latency and failures every 10 s):

 TERMINAL C 

| kubectl -n "$NS" logs -f job/loadgen |
| --- |
Terminal A, every ~30 s, for the evidence table:

 TERMINAL A 

| kubectl -n "$NS" top pods -l app=api |
| --- |
Terminal B shows utilization and replicas as they change. When the replica count changes, see *why* in terminal A (Events at the bottom):

 TERMINAL A 

| kubectl -n "$NS" describe hpa api |
| --- |
 STEP 4   Stop the load and watch scale-down

The load stops by itself after 240 s (or stop it early: kubectl -n "$NS" delete job loadgen).

How long after the load stopped did the replica count drop?

This HPA declares a 60 s scale-down stabilization window; the default is 300 s. Why would the default be so much longer than the scale-up reaction?

 STEP 5   Exceed the memory limit

The load is over, so a container restart no longer disturbs the autoscaler. The client Pod contains a small helper, cli.py, which sends requests to the API through the Service. You run it with kubectl exec. Ask one API Pod to allocate 100 MB (fits under the 256Mi limit):

| kubectl -n "$NS" exec deploy/client -- python cli.py get "/api/alloc?mb=100" |
| --- |


|  PREDICT FIRST:   what happens to the container when it is asked for 300 MB?My prediction |
| --- |


| kubectl -n "$NS" exec deploy/client -- python cli.py get "/api/alloc?mb=300" |
| --- |
Compare the two answers, then look at the restarts:

| kubectl -n "$NS" get pods -l app=api -o 'custom-columns=NAME:.metadata.name,RESTARTS:.status.containerStatuses[0].restartCount,LAST:.status.containerStatuses[0].lastState.terminated.reason,EXIT:.status.containerStatuses[0].lastState.terminated.exitCode' |
| --- |
Which Pod changed? What do LAST and EXIT say, and what do they mean?

 STEP 6   Clean up for the next lab

The apply goes back to a fixed 2 replicas:

| kubectl -n "$NS" delete job loadgen --ignore-not-foundkubectl -n "$NS" delete hpa apikubectl -n "$NS" apply -f k8s/lab3/api.yamlkubectl -n "$NS" get deploy api |
| --- |
Evidence (one per pair)

Team  	   Names  	

| Time | CPU utilization (HPA) | Replicas | Load p50 / p95 latency | Notes |
| --- | --- | --- | --- | --- |
| baseline |  |  | – |  |
| +30 s |  |  |  |  |
| +60 s |  |  |  |  |
| +90 s |  |  |  |  |
| … |  |  |  |  |
| load stopped |  |  |  |  |
| scaled down |  |  |  |  |


|  EXPLAIN:   why did the replica count change when it did, and not immediately? |
| --- |


|  QUESTION:   why might adding replicas fail to improve response time? Think of a shared database, exhausted node capacity, connection limits, and work that does not use CPU. |
| --- |
Kubernetes Workshop · Lab 4

Configuration and persistent storage

Time: 30 minutes.   Roles: swap driver and observer.

 STEP 0   Terminals

If you need new terminals, run this in **each** one first:

| cd ~/kubernetes-workshopexport KUBECONFIG=~/**team-XX**.kubeconfigexport NS=**team-XX** |
| --- |


| Terminal | Role | Started in |
| --- | --- | --- |
| A: Commands | All commands below, unless a step says otherwise | now |
| B: Pods | kubectl -n "$NS" get pods -o wide -w --output-watch-events (all Pods, including the database) | now |
| C: Traffic | Step 2: client summaries. Step 5: database reads | Step 2 |
Start terminal B now (stop the Lab 3 watches with Ctrl+C first):

 TERMINAL B 

| kubectl -n "$NS" get pods -o wide -w --output-watch-events |
| --- |
Then, in terminal A (the first line is a safety net in case the Lab 3 cleanup was skipped):

 TERMINAL A 

| kubectl -n "$NS" delete hpa api --ignore-not-foundkubectl -n "$NS" apply -f k8s/lab4/configmap.yaml -f k8s/lab4/api.yamlkubectl -n "$NS" rollout status deployment/api --timeout=90s |
| --- |
As in Lab 3, check the app with cli.py, the helper in the client Pod:

| kubectl -n "$NS" exec deploy/client -- python cli.py info |
| --- |
⚠ **Do not delete the PersistentVolumeClaim** (data-postgres-0) at any point. That deletes your data.

 STEP 1   Inspect configuration and credentials

| kubectl -n "$NS" get configmap app-config -o yamlkubectl -n "$NS" get secret db-credentials -o yaml |
| --- |
Which of the two holds the banner text, and which holds the database password? Now decode the password:

| kubectl -n "$NS" get secret db-credentials -o 'jsonpath={.data.POSTGRES_PASSWORD}' | base64 -d; echo |
| --- |
Is a Secret encrypted? Who can read it? (These are disposable workshop credentials. Never copy real credentials into an evidence sheet.)

 STEP 2   Change the configuration

Find the banner in k8s/lab4/api.yaml: how does it get into the container?

Terminal C, follow the client (leave it running until Step 5):

 TERMINAL C 

| kubectl -n "$NS" logs -f deploy/client | grep -A3 'last 10s' |
| --- |
Edit k8s/lab4/configmap.yaml and change the BANNER text, then apply only the ConfigMap:

| kubectl -n "$NS" apply -f k8s/lab4/configmap.yaml |
| --- |


|  PREDICT:   what will the running Pods show? Wait 30 s, then check a few times (requests go to different Pods):

| kubectl -n "$NS" exec deploy/client -- python cli.py infokubectl -n "$NS" exec deploy/api -- printenv BANNER |
| --- |
My prediction

 |
| --- |
Did terminal B show any Pod changes? Now restart the Pods through a rolling update (watch terminals B and C), and check again:

| kubectl -n "$NS" rollout restart deployment/apikubectl -n "$NS" rollout status deployment/api --timeout=90skubectl -n "$NS" exec deploy/client -- python cli.py info |
| --- |
 STEP 3   Create records

Use your pair number so you can recognise your records:

| kubectl -n "$NS" exec deploy/client -- python cli.py add "**Pair XX**: first record"kubectl -n "$NS" exec deploy/client -- python cli.py add "**Pair XX**: second record"kubectl -n "$NS" exec deploy/client -- python cli.py list |
| --- |
 STEP 4   Inspect the database storage

| kubectl -n "$NS" get statefulset,pod,pvc -l app=postgreskubectl -n "$NS" get pvckubectl -n "$NS" get pvc data-postgres-0 -o 'jsonpath={.metadata.uid} {.spec.volumeName}{"\n"}'kubectl -n "$NS" get pod postgres-0 -o 'jsonpath={.metadata.uid}{"\n"}' |
| --- |
Record the PVC UID, the volume name and the Pod UID.

 STEP 5   Replace the database Pod

In terminal C, stop the client log (Ctrl+C) and instead read records once per second. (The client log only calls /api/info, which never touches the database.)

 TERMINAL C 

| kubectl -n "$NS" exec deploy/client -- python cli.py watch /api/feedback |
| --- |


|  PREDICT FIRST:   what will the new database Pod be called? Will the records survive? Will the API Pods restart?My prediction |
| --- |
In terminal A, delete **only the Pod**:

 TERMINAL A 

| kubectl -n "$NS" delete pod postgres-0 |
| --- |
Watch terminal B until postgres-0 is 1/1 Running again, and terminal C for failed reads. Then, in terminal A:

 TERMINAL A 

| kubectl -n "$NS" exec deploy/client -- python cli.py listkubectl -n "$NS" get pvc data-postgres-0 -o 'jsonpath={.metadata.uid} {.spec.volumeName}{"\n"}'kubectl -n "$NS" get pod postgres-0 -o 'jsonpath={.metadata.uid}{"\n"}'kubectl -n "$NS" get pods -l app=api |
| --- |
Did the API Pods restart? Why not? What did users see during the restart (terminal C)? For how long? Stop the reads in terminal C with Ctrl+C.

Evidence (one per pair)

Team  	   Names  	

|  | Before | After |
| --- | --- | --- |
| Banner (running Pods) |  | after ConfigMap change: … / after restart: … |
| Record IDs |  |  |
| postgres-0 Pod UID |  |  |
| PVC UID and volume name |  |  |
| Failed reads during DB restart | – |  |


|  EXPLAIN:   why did the banner not change until the restart? Why did the records survive although the Pod was replaced? |
| --- |


|  QUESTION:   what did this experiment prove about persistence, and what did it **not** prove about backup or availability? What would happen if the PVC were deleted, or the node's disk failed? |
| --- |
Kubernetes Workshop · Lab 5

Separate network access from API permissions

Time: 30 minutes.   Roles: swap driver and observer.

Two different questions, two different Kubernetes mechanisms:

**Network:** which Pods may *connect* to which? → **NetworkPolicy**

**API permissions:** who may *run which kubectl command*? → **RBAC** (Role, RoleBinding)

 STEP 0   Terminals

Your instructor tells you the name of the instructor namespace. Run the export INSTR line in every terminal, including the ones you keep from Lab 4: this lab uses $INSTR throughout. If you need new terminals, run all four lines in **each** one first.

| cd ~/kubernetes-workshopexport KUBECONFIG=~/**team-XX**.kubeconfigexport NS=**team-XX**export INSTR=**<instructor-namespace>** |
| --- |


| Terminal | Role | Started in |
| --- | --- | --- |
| A: Commands | All commands below, unless a step says otherwise | now |
| B: Reads | Reads through the API **and** the database once per second: must keep working | Step 2 |
| C: Free | For your own checks | – |
 STEP 1   Who can reach the database now?

|  PREDICT FIRST:   the client Pod never needs the database. Can it connect to it anyway? Can it reach the *instructor's* database, in another namespace?My prediction |
| --- |


| kubectl -n "$NS" exec deploy/client -- python cli.py tcp postgres 5432kubectl -n "$NS" exec deploy/client -- python cli.py listkubectl -n "$NS" exec deploy/client -- python cli.py tcp postgres.$INSTR 5432kubectl -n "$NS" get networkpolicy |
| --- |
cli.py tcp opens a plain TCP connection and reports OPEN or BLOCKED/FAILED. cli.py list goes the normal way: client → API → database. Fill in the first column of the connectivity matrix below.

 STEP 2   Allow only the API to reach the database

Read k8s/lab5/db-networkpolicy.yaml. Which Pods does it protect? Who may connect, on which port? Compare the from label with your Pods' labels:

| kubectl -n "$NS" get pods --show-labels |
| --- |


|  PREDICT:   after applying it, what will each of the three Step 1 commands print?My prediction |
| --- |
Terminal B, start reading once per second (leave it running):

 TERMINAL B 

| kubectl -n "$NS" exec deploy/client -- python cli.py watch /api/feedback |
| --- |
Terminal A, apply the policy and look at it:

 TERMINAL A 

| kubectl -n "$NS" apply -f k8s/lab5/db-networkpolicy.yamlkubectl -n "$NS" describe networkpolicy db-allow-api |
| --- |
Retest (each cli.py tcp opens a fresh connection):

| kubectl -n "$NS" exec deploy/client -- python cli.py tcp postgres 5432kubectl -n "$NS" exec deploy/client -- python cli.py listkubectl -n "$NS" exec deploy/client -- python cli.py tcp postgres.$INSTR 5432 |
| --- |
Did terminal B show any errors while you applied the policy? A blocked connection takes about 3 seconds and says timed out. Why a timeout, not "refused"?

 STEP 3   What may you do with kubectl?

Your access file belongs to a ServiceAccount called student. Who are you?

| kubectl -n "$NS" auth whoami |
| --- |


|  PREDICT EACH ANSWER FIRST (YES/NO), THEN CHECK:    |
| --- |


| kubectl -n "$NS" auth can-i list podskubectl auth can-i list pods -n $INSTRkubectl -n "$NS" auth can-i get secretskubectl -n "$NS" auth can-i delete persistentvolumeclaimskubectl -n "$NS" auth can-i create networkpolicieskubectl -n "$NS" auth can-i create podskubectl -n "$NS" auth can-i delete deploymentskubectl auth can-i list nodes |
| --- |
The full list, and where it comes from:

| kubectl -n "$NS" auth can-i --listkubectl -n "$NS" get role,rolebindingkubectl -n "$NS" describe rolebinding studentkubectl -n "$NS" describe role student |
| --- |
Why may you delete a Deployment but not the database volume? Why may you create Deployments but not Pods directly?

 STEP 4   Clean up

Leave your policy in place unless your instructor says otherwise. Stop the reads in terminal B with **Ctrl+C**.

Evidence (one per pair)

Team  	   Names  	

Connectivity matrix (OPEN / BLOCKED, or ✓ / ✗ for cli.py list)

| Connection | Before any policy | After your policy |
| --- | --- | --- |
| your client → your database (tcp postgres 5432) |  |  |
| your client → API → your database (cli.py list) |  |  |
| your client → instructor's database (tcp postgres.$INSTR 5432) |  |  |
API permission matrix

| Question (kubectl auth can-i …) | Predicted | Answer |
| --- | --- | --- |
| list pods (own namespace) |  |  |
| list pods in the instructor namespace |  |  |
| get secrets |  |  |
| delete persistentvolumeclaims |  |  |
| create networkpolicies |  |  |
| create pods |  |  |
| delete deployments |  |  |
| list nodes |  |  |


|  EXPLAIN IN 2–3 SENTENCES:   RBAC denied nothing in Step 2, and the NetworkPolicy changed nothing about your kubectl permissions. What does each one control? |
| --- |


|  QUESTION:   why can a team that can create arbitrary Pods (or Deployments) in its namespace generally not be isolated from that namespace's Secrets merely by denying direct Secret reads? Think about how a container in a Pod can get a Secret’s value. |
| --- |
Kubernetes Workshop · Final challenge

Incident challenge

Time: 35 minutes: 5 briefing, 22 investigating, 8 explaining to another pair.   Roles: one driver, one observer, as in the labs. Swap halfway.

Your instructor has reset your namespace to the same healthy state for every pair (the end of Labs 4 and 5: the API with its probes, the ConfigMap, the client, the database and its network rule), then changed **one** thing. Something no longer works the way it should. Your job:

1. **Find the cause** from what the cluster shows you.

2. **Repair it** with the smallest possible change.

3. **Prove** that it works again, and that nothing you were meant to protect got weaker.

 STEP 0   Terminals and your incident report

Same three terminals as in the labs (cd ~/kubernetes-workshop, export KUBECONFIG=..., export NS=team-XX in each). Terminal B, watch the Pods:

 TERMINAL B 

| kubectl -n "$NS" get pods -o wide -w --output-watch-events |
| --- |
Terminal C, watch what the client sees:

 TERMINAL C 

| kubectl -n "$NS" logs -f deploy/client |
| --- |
Terminal A, read your incident report: what users noticed, and when.

 TERMINAL A 

| kubectl -n "$NS" get configmap incident-report -o yaml |
| --- |


|  PREDICT FIRST:   from the report alone, which component do you suspect? Write it down before you run anything else.My prediction |
| --- |
Rules

**Evidence first, then repair.** Write down what you saw before you change anything.

**Don't re-apply the lab files**, and don't delete and recreate objects to make the problem go away. Find the one thing that's wrong.

**Change as little as possible.** One field, if you can.

**Never delete the PersistentVolumeClaim** data-postgres-0.

Documentation and AI assistants are allowed, but check every explanation against what *your* cluster shows.

Stuck for 5 minutes? Ask. Your instructor will answer with a question.

Commands that help

None of these tells you the answer; together they show you what the cluster thinks.

| Question | Commands |
| --- | --- |
| What exists, and is it healthy? | kubectl -n "$NS" get deploy,rs,pods,svc,configmap,networkpolicy |
| What happened recently? | kubectl -n "$NS" get events --sort-by=.lastTimestamp |
| Why is this object in this state? | kubectl -n "$NS" describe pod <name> (also deploy, svc, networkpolicy): read the **Events** at the bottom |
| What does the app say? | kubectl -n "$NS" logs <pod>, and logs --previous <pod> for a container that restarted |
| Where does the Service send traffic? | kubectl -n "$NS" get endpointslices -l kubernetes.io/service-name=api and kubectl -n "$NS" get pods --show-labels |
| Is a release progressing? | kubectl -n "$NS" rollout status deployment/api and rollout history deployment/api |
| What exactly is configured? | kubectl -n "$NS" get <kind> <name> -o yaml |
| What do users get? | kubectl -n "$NS" exec deploy/client -- python cli.py info (also list, get <path>) |
| Can one Pod reach another? | kubectl -n "$NS" exec <pod> -- python cli.py tcp <host> <port> |
| What can the nodes offer? | kubectl get nodes --show-labels and kubectl describe node <name> |
Explaining to another pair (last 8 minutes)

Your instructor pairs you with a team that had a different incident. Each pair explains in 3 minutes: the symptom, the evidence that led to the cause, the component that reacted, the repair, the proof. Listen for: which evidence would have told the two incidents apart?

**Done early?** Tell your instructor: you may get a second incident.

Evidence (one per pair)

Team  	   Names  	

|  | Your answer |
| --- | --- |
| Prediction (from the report, before any command) |  |
| Observed evidence (commands and the lines that mattered) |  |
| Cause, and the component responsible (scheduler, kubelet, a controller, the Service, the network rule …) |  |
| Repair (the exact change or command) |  |
| Recovery check (what you ran, what it showed; what’s still protected) |  |
| One limitation (what would this repair *not* have fixed, or what could still go wrong?) |  |
**Graded out of 10:** diagnosis 4 (a correct cause, supported by evidence from the cluster), repair 3 (small and appropriate), explanation 2 (which control loop reacted, and one limitation), verification 1 (a check showing recovery *and* that the intended restrictions still hold).

Kubernetes Workshop · Lab 6

Build a CI/CD pipeline

Homework

Time: about 2–3 hours, at home.   You need: a GitHub account. No Google Cloud account, no workshop cluster, nothing to pay.

In the workshop, you released new versions by hand: edit a manifest, kubectl apply, watch the rollout. Here you build a **pipeline** that does it for every commit, and that refuses to release a commit whose tests fail. How you build it is up to you. AI tools are allowed and expected; the rules are at the end, before the Evidence page.

The goal

Write a GitHub Actions workflow for Campus Feedback that meets these five criteria:

1. **A failing unit test stops the pipeline.** Nothing is built, pushed or deployed.

2. **The image is tagged with the commit** and pushed to a registry.

3. **The pipeline deploys to a Kubernetes cluster and waits for the rollout.** A rollout that doesn't finish makes the pipeline fail.

4. **A smoke test checks a real HTTP response** through the Service: the version the API reports, and one feedback record stored and read back. A Pod that is Running isn't proof.

5. **The running image can be traced back to the commit:** commit → image digest → the digest the Pod actually runs.

The cluster is a **kind** cluster that your pipeline creates inside GitHub's runner. It exists only while the run lasts. A real pipeline deploys to a cluster that keeps running; the commands are the same.

 STEP 0   Your copy of the repo

1. On GitHub, **fork** this repository (button top right). Your pipeline runs in your fork.

2. Open the **Actions** tab of your fork. If GitHub asks, enable workflows for the fork.

3. Clone your fork (Cloud Shell or your laptop), replacing <your-fork-link>:

| git clone <your-fork-link> kubernetes-workshopcd kubernetes-workshop |
| --- |
Workflows live in .github/workflows/ in the repo; that folder doesn't exist yet. You create it.

 STEP 1   Run the unit tests yourself (optional)

The tests are in app/tests/. They need no database. You need **Python 3.10 to 3.13**: Python 3.14 doesn't work yet, because one of the app's libraries has no build for it. Check with python3 --version. If it shows 3.14, use python3.13 in the first line below instead (on macOS: brew install python@3.13).

| python3 -m venv .venv.venv/bin/pip install -r app/requirements-dev.txt.venv/bin/python -m pytest app |
| --- |
**✓** 8 passed. Your pipeline runs the same command.

 STEP 2   Build the pipeline

Work through the criteria in any order. Push often: every push runs the workflow, and the Actions tab shows each job's log. Use a hint only when you're stuck.

|  HINT   **The overall shape**Three jobs: test, then build, then deploy. A job runs after another one only if you say so with needs:. If a job it needs fails, it's **skipped**. That is criterion 1.The hints use $NS for the namespace, like the labs. Set it once for the whole workflow, in a top-level env: block with NS: team-01. |
| --- |


|  HINT   **The test job**actions/checkout, then actions/setup-python with Python 3.13 (the version in app/Dockerfile), then install app/requirements-dev.txt and run python -m pytest app. |
| --- |


|  HINT   **Building and pushing the image (criterion 2)**Registry: GitHub's own, ghcr.io. Log in with docker/login-action, user ${{ github.actor }}, password ${{ secrets.GITHUB_TOKEN }}. The job needs permissions: packages: write.Image name: ghcr.io/<your-user>/campus-feedback. Registry names must be **lowercase**, and your GitHub user name may not be.Tag: the commit, ${{ github.sha }}.docker/build-push-action builds from ./app and pushes. Pass the build argument APP_VERSION=${{ github.sha }}: then the API reports the commit as its version, which your smoke test can check.The action's output digest is the image digest (sha256:...). Pass it to the next job with job outputs:. |
| --- |


|  HINT   **A cluster, and the database (criterion 3)**helm/kind-action creates a kind cluster in the runner; kubectl then points at it.Create the namespace team-01, then deploy the database with the repo's own script: ./scripts/deploy-db.sh team-01 (it waits until postgres-0 is ready).Deploy the API like Lab 4: k8s/lab4/configmap.yaml and k8s/lab4/api.yaml, but with **your** image instead of the workshop's. Deploy it **by digest** (ghcr.io/<your-user>/campus-feedback@sha256:...), not by tag: a digest can't be moved to another image later.Your package on ghcr.io is private, so the cluster needs credentials to pull it: an image pull secret (kubectl -n "$NS" create secret docker-registry ... with the run's token) that the Deployment uses. (Alternative: kind load docker-image copies the image straight into the cluster, but then the Pod's digest is not the registry's, and criterion 5 gets harder.)Wait with kubectl -n "$NS" rollout status deployment/api --timeout=180s. It exits with an error if the rollout doesn't finish, which fails the job. |
| --- |


|  HINT   **The smoke test (criterion 4)**From **inside** the cluster, through the Service name http://api, as in the labs. The API image contains cli.py, so one way is:

| kubectl -n "$NS" exec deploy/api -- python cli.py infokubectl -n "$NS" exec deploy/api -- python cli.py add "smoke test"kubectl -n "$NS" exec deploy/api -- python cli.py list |
| --- |
Make the job **fail** if the version isn't the commit, or the record doesn't come back. |
| --- |


|  HINT   **Traceability (criterion 5)**Print the digest the running Pod uses:

| kubectl -n "$NS" get pods -l app=api -o jsonpath='{.items[*].status.containerStatuses[0].imageID}' |
| --- |
Compare it with the digest output of the build. GitHub can show values on the run's summary page ($GITHUB_STEP_SUMMARY), so you don't have to search the logs. |
| --- |
 STEP 3   Prove the gate

Make a careless edit: in app/main.py, change the feedback limit max_length=500 to max_length=50. Commit and push it.

|  PREDICT FIRST:   which jobs run? Is a new image pushed?My prediction |
| --- |
Then look at the run: which job failed, which test, and what happened to build and deploy? Check the packages page of your fork (your profile → **Packages**): is there an image for this commit? Then undo the edit, push, and check that the run is green again.

 STEP 4   Trace one release

Take your last green run and fill in the evidence table: commit, image tag, image digest, the Pod's imageID, and what the smoke test got back. Do they all point to the same thing?

 STEP 5   Decide

The pipeline is green, the release is live, and then something goes wrong. For each case: would you **roll back** (redeploy the previous digest), **fix forward** (a new commit through the pipeline), or **stop** and do something else first? Why?

1. The new release stays unready. The rollout stalls, the old Pods still serve.

2. A bug in a new text field: the fix is one line, the tests for it are written, and no data has changed.

3. The new release changed the database: it renamed a column. The old version reads the old column name.

 OPTIONAL   Extensions

**A release that is never ready.** Build one with the build argument APP_FAULT=never-ready. What does rollout status do, what does your pipeline do, and does Kubernetes roll back on its own?

**A manual approval** before deploying: GitHub **environments** with required reviewers.

**Logging in to a real cloud without a stored password:** read how GitHub's OpenID Connect tokens work with Google Cloud's Workload Identity Federation. Which secrets would your pipeline no longer need?

Rules

Use any tools, AI included. But you must be able to explain **every line** of your workflow: what it does, and what happens if it fails.

The evidence comes from **your own** runs, not from someone else's.

Evidence

Name  	

|  | Your answer |
| --- | --- |
| Link to the red run (Step 3) |  |
| Which job failed, which test, which jobs were skipped |  |
| New image pushed for the red commit? How did you check? |  |
| Link to the green run |  |
| Commit ID |  |
| Image tag |  |
| Image digest (from the build) |  |
| imageID of the running Pod |  |
| Smoke test: version reported, record read back |  |
| Step 5: your decisions and reasons (1, 2, 3) |  |


|  QUESTION:   where does CI end and Kubernetes take over? Name one thing your pipeline decides, and one thing only Kubernetes does. |
| --- |


|  QUESTION:   what does a green run prove, and what doesn't it prove? |
| --- |


|  QUESTION:   you redeploy the previous digest. What does that **not** undo? |
| --- |

