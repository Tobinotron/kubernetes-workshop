# Incident challenge

**Time:** 35 minutes: 5 briefing, 22 investigating, 8 explaining to another pair. **Roles:** one
driver, one observer, as in the labs. Swap halfway.

Your instructor has reset your namespace to the same healthy state for every pair (the end of
Labs 4 and 5: the API with its probes, the ConfigMap, the client, the database and its network
rule), then changed **one** thing. Something no longer works the way it should. Your job:

1. **Find the cause** from what the cluster shows you.
2. **Repair it** with the smallest possible change.
3. **Prove** that it works again, and that nothing you were meant to protect got weaker.

## Step 0: Terminals and your incident report

Same three terminals as in the labs (`cd ~/kubernetes-workshop`, `export KUBECONFIG=...`,
`export NS=team-XX` in each). Terminal B, watch the Pods:

```bash
kubectl -n "$NS" get pods -o wide -w --output-watch-events
```

Terminal C, watch what the client sees:

```bash
kubectl -n "$NS" logs -f deploy/client
```

Terminal A, read your incident report: what users noticed, and when.

```bash
kubectl -n "$NS" get configmap incident-report -o yaml
```

**Predict first:** from the report alone, which component do you suspect? Write it down before you
run anything else.

## Rules

- **Evidence first, then repair.** Write down what you saw before you change anything.
- **Don't re-apply the lab files**, and don't delete and recreate objects to make the problem go
  away. Find the one thing that's wrong.
- **Change as little as possible.** One field, if you can.
- **Never delete the PersistentVolumeClaim** `data-postgres-0`.
- Documentation and AI assistants are allowed, but check every explanation against what *your*
  cluster shows.
- Stuck for 5 minutes? Ask. Your instructor will answer with a question.

## Commands that help

None of these tells you the answer; together they show you what the cluster thinks.

| Question | Commands |
|---|---|
| What exists, and is it healthy? | `kubectl -n "$NS" get deploy,rs,pods,svc,configmap,networkpolicy` |
| What happened recently? | `kubectl -n "$NS" get events --sort-by=.lastTimestamp` |
| Why is this object in this state? | `kubectl -n "$NS" describe pod <name>` (also `deploy`, `svc`, `networkpolicy`): read the **Events** at the bottom |
| What does the app say? | `kubectl -n "$NS" logs <pod>`, and `logs --previous <pod>` for a container that restarted |
| Where does the Service send traffic? | `kubectl -n "$NS" get endpointslices -l kubernetes.io/service-name=api` and `kubectl -n "$NS" get pods --show-labels` |
| Is a release progressing? | `kubectl -n "$NS" rollout status deployment/api` and `rollout history deployment/api` |
| What exactly is configured? | `kubectl -n "$NS" get <kind> <name> -o yaml` |
| What do users get? | `kubectl -n "$NS" exec deploy/client -- python cli.py info` (also `list`, `get <path>`) |
| Can one Pod reach another? | `kubectl -n "$NS" exec <pod> -- python cli.py tcp <host> <port>` |
| What can the nodes offer? | `kubectl get nodes --show-labels` and `kubectl describe node <name>` |

More in the [cheat sheet](cheat-sheet.md).

## Explaining to another pair (last 8 minutes)

Your instructor pairs you with a team that had a different incident. Each pair explains in 3
minutes: the symptom, the evidence that led to the cause, the component that reacted, the repair,
the proof. Listen for: which evidence would have told the two incidents apart?

Done early? Tell your instructor: you may get a second incident.

---

## Evidence (one per pair)

| | Your answer |
|---|---|
| **Prediction** (from the report, before any command) | |
| **Observed evidence** (commands and the lines that mattered) | |
| **Cause, and the component responsible** (scheduler, kubelet, a controller, the Service, the network rule …) | |
| **Repair** (the exact change or command) | |
| **Recovery check** (what you ran, what it showed; what's still protected) | |
| **One limitation** (what would this repair *not* have fixed, or what could still go wrong?) | |

**Graded out of 10:** diagnosis 4 (a correct cause, supported by evidence from the cluster),
repair 3 (small and appropriate), explanation 2 (which control loop reacted, and one limitation),
verification 1 (a check showing recovery *and* that the intended restrictions still hold).

> **On your own** (your own kind cluster): you need someone to break something for you. Take
> turns with a friend: one changes **one** thing in the namespace (a label, a probe, a resource
> request, a network rule) while the other looks away; the other finds and repairs it with the
> commands above. Afterwards, return to the start with `NS=team-01 ./scripts/reset-lab.sh`.
