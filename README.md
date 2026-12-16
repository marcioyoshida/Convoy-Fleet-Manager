# Convoy Fleet Manager

**A POSIX-like shell whose primitives are Kubernetes objects.** `ps` lists Jobs, Deployments and Workflows as processes. `kill` scales, suspends or freezes them. `batch` queues work through Kueue. A pipeline compiles into a cached, partitioned DAG that runs the real `grep`, `sort` and `awk` over the cluster, without rewriting them.

> **Status: M0 (design) closed 2026-12-14, M1 (toolbox) closed 2026-12-15.** This repository holds the architecture, the decisions and the reviewed research; all 37 ADRs are accepted. The toolbox image, its artifact helpers, its four merge programs and the command annotation database are in [toolbox/](toolbox/README.md), and the M1 exit test passes inside the image in CI. The next milestone is M2, the session; see [ROADMAP.md](ROADMAP.md).

---

## Why

Kubernetes won the infrastructure layer and lost the user interface. Running a thousand copies of a script, training a model on 64 GPUs, or scheduling a nightly Spark job all mean writing YAML, learning a framework's execution model, or both. Machine-learning teams still choose Slurm over Kubernetes for exactly one reason: `sbatch` is a shell command and a PyTorchJob is not.

The shell is the most successful composition interface ever built. Convoy puts it back on top of the cluster that teams already own.

The idea is not new. Plan 9 gave every process its own namespace, Slurm gave batch its verbs, Modal turned functions into containers, Dagger put content-addressed caching under a shell syntax, and PaSh showed how to parallelize unmodified Unix pipelines. Convoy's contribution is combining them on Kubernetes with the leaks named and handled rather than hidden.

## What Convoy is

- **A session.** A server-side object, one per user, that parses commands, plans them, runs small ones itself, and records every command; a controller beside it writes every receipt, so losing the session pod loses only the small commands in flight (ADR 0020). The laptop runs a thin terminal. Disconnecting changes nothing.
- **A planner.** Pipelines, loops and `xargs` compile to a DAG. Each stage runs in one of three backends, in order: locally in the session, in one pod split across cores, or distributed across Indexed Jobs or Argo Workflows. The input size, which is known, decides. The output size, which is not, is never guessed.
- **A toolbox.** One image carrying the real POSIX utilities, a real init, and artifact helpers. Every command carries an annotation that says whether it can run over partitions and how its outputs merge. Unknown commands run on one node, and `explain` says why.
- **A contract.** A process does not exit, it converges or it does not. Every plan carries a best case, a floor, a deadline and a budget. Exit codes are derived from the contract, and a preempted pod never counts as a failure.
- **A ledger.** Cost is a band at dry-run, a column in `ps` at runtime, and a receipt at the end. The receipt is the run history that tightens the next estimate.

## What Convoy is not

- Not a translation of `grep`, `awk` or `sort` into Spark or SQL. The binaries run unchanged; results are identical to Linux by construction.
- Not a stream processor. A pipe is a staged, content-addressed artifact. Streams are opt-in and lose caching, and the planner says so.
- Not a platform-as-a-service. The platform team owns the defaults, the storage classes, the queues and the packages. Convoy makes those defaults visible through `explain`, not invisible.
- Not an emulation of the kernel. `fork`, `ptrace`, shared memory and real-time scheduling do not cross pod boundaries. Where POSIX semantics cannot hold, the difference is surfaced.

## The three definitions

| Term | Convoy definition | Why it matters |
|---|---|---|
| **Pipe** | A staged, typed, content-addressed artifact between two stages. | Reruns skip unchanged stages. A restart downstream loses nothing. |
| **Command** | A verb with a declared class: stateless, aggregate, pattern, limit, fan-in, fan-out, typed, or unknown. | The class is the optimizer's algebra. Without it there is nothing to reason about. |
| **Session** | A server-side process that owns the mount table, the env, the cwd (cluster, namespace, path), and the audit stream. | Every other abstraction stores its state here. |

## A session, end to end

```sh
$ cd /clusters/prod-east/teams/data
$ ls /s3/logs/2026-11/ | wc -l
1648

$ explain 'cat /s3/logs/2026-11/*.log | grep error | awk "{print $1}" | sort | uniq -c | sort -rn | head -n 20'
plan 7f3a…  backend: distributed   input: 412 GiB (1 648 objects)   partitions: 1 648
  stage 1  map     [grep | awk | sort]       stateless+partial   1 648 × 256 MiB   cached: 0
  stage 2  merge   [sort -m | uniq -c]       global order         64-way tree
  stage 3  tail    [sort -rn | head -n 20]   topk_rewrite at stage 1 ✓
exit contract: floor 100 %   deadline: none   budget: none
cost band: $3.10 – $5.40   (compute $2.9–4.8, S3 GET 1 648 × $0.0004)
requires: argo ✓  artifact store ✓  toolbox 1.4 ✓

$ batch --min-success=95% --budget=10 'cat /s3/logs/2026-11/*.log | grep error | … | head -n 20' > top-errors.txt
[5678] queued in team-data (position 2)

$ ps
PID   TYPE      STAGES  PARTS  DONE   COST    STATE
5678  pipeline  3       1648   1203   $2.14   running
5001  training  1       64gpu  -      $412    running (preemptible, ckpt 12 min ago)

$ wait 5678; echo $?
0
$ time 5678
wall 11m02s   cpu 41h12m   partitions 1648 (1648 ok)   cache hits 0   cost $4.31

$ kill -STOP 5001        # cgroup freeze, memory intact, still billed
$ kill 5001              # scale to zero, checkpoint and volumes retained
```

Everything above is specified in [docs/pipeline-compiler.md](docs/pipeline-compiler.md) and [docs/debate-review.md](docs/debate-review.md). None of it runs yet.

## Architecture

The layered view, with the decision record behind each box. [docs/architecture.md](docs/architecture.md) walks through it.

```mermaid
graph TB
    subgraph User["👤 User perspective (virtual)"]
        direction TB
        Terminal["Terminal, thin client<br/>WebSocket attach, detach, reattach<br/>works from any device"]
        Shell["POSIX-like shell<br/>ps · top · kill · wait · time<br/>cd · ls · df · mount · export<br/>pipelines · batch · run · scale"]
        Scripts["Existing scripts and tools<br/>bash · make · xargs · CI pipelines<br/>agent orchestration"]
        Mental["Familiar mental model<br/>processes · files · env<br/>crontabs · pipes · devices"]
    end

    subgraph Session["⚙️ Session pod, one per user per residency (ADR 0005, 0020)"]
        direction TB
        Parser["Parser<br/>POSIX grammar to AST<br/>reuses mvdan/sh"]
        Planner["Planner and pipeline compiler<br/>stages · partitions · backend choice<br/>completion contract · cost band<br/>explain (ADR 0001, 0003, 0004, 0013)"]
        Annot["Annotation database<br/>stateless · aggregate · pattern · limit<br/>fan-in · fan-out · typed · non-parallel<br/>(ADR 0002)"]
        Mounts["Mount table and device tree<br/>/dev/k8s · /dev/queue · /dev/table by-id and views · /sys<br/>/clusters · /pvc · /s3 · /queues · /tables · /artifacts<br/>(ADR 0011, 0012, 0015)"]
        State["Env table · cwd (cluster, namespace, path)<br/>secret references (ADR 0007)<br/>signal router (ADR 0008)<br/>approvals on the process (ADR 0017)"]
        Audit["Audit stream · receipts<br/>stdout is an artifact, stderr a log,<br/>exit code a receipt (ADR 0009)"]
    end

    subgraph Backends["🚀 Execution backends, local first (ADR 0003)"]
        direction LR
        Local["Local<br/>real binaries, real pipes<br/>inside the session pod"]
        ParLocal["Parallel-local<br/>one toolbox pod<br/>tmpfs split and merge"]
        Indexed["Distributed<br/>Indexed Job, map and merge<br/>successPolicy · backoffLimitPerIndex"]
        Argo["Distributed DAG<br/>Argo Workflow<br/>for · tee · conditionals · fan-out"]
    end

    subgraph K8s["☸️ Kubernetes API servers, one per cluster, no federation"]
        direction TB
        Workloads["Workloads<br/>Pod · Job · CronJob · Deployment<br/>convoy.io labels, CEL admission (ADR 0018)<br/>podFailurePolicy · do-not-disrupt"]
        Storage["Storage<br/>PVC · StorageClass · VolumeSnapshot<br/>CSI · ReadWriteOncePod"]
        Identity["Identity and config<br/>user · groups · service identity per group (ADR 0016)<br/>ServiceAccount · workload identity · Secrets Store CSI<br/>ConfigMap · Lease · owner labels · CEL admission"]
        Platform["Platform components, reported by caps<br/>Kueue · Argo Workflows · node agent (cgroup freeze)<br/>DRA · Gateway · NetworkPolicy (ADR 0019) · OpenCost<br/>Strimzi · Flink operator · packages via GitOps (ADR 0010)"]
        Inventory["Fleet inventory, the udev of /dev/k8s<br/>Argo CD cluster secrets or Cluster API<br/>by-id · views · permissions · hotplug events"]
    end

    subgraph Infra["🏗️ Underlying infrastructure"]
        direction LR
        Clusters["Clusters as devices<br/>EKS · AKS · GKE · on-prem<br/>edge · constellation"]
        Runtime["Container runtime<br/>CNI · CSI drivers<br/>CRI-O for checkpoint, restore"]
        CAS["Content-addressed artifact store<br/>S3 · GCS · Blob · MinIO<br/>id = sha256(cmd, toolbox, env, inputs, partition)"]
        Queues["Logs and queues as devices<br/>Kafka · Redpanda · NATS · SQS, in or outside a cluster<br/>bounded read = file, follow = stream, write = side effect (ADR 0012)"]
        Tables["Tables and catalogs as devices<br/>Iceberg · Delta · Hudi · BigQuery · Snowflake<br/>a read pins a snapshot, a write is one commit (ADR 0015)"]
        Cloud["Cloud identity and pricing<br/>STS · Entra ID · GCP SA<br/>price lists for the cost band"]
    end

    Mental --> Shell
    Shell --> Terminal
    Scripts --> Terminal
    Terminal --> Parser

    Parser --> Planner
    Annot --> Planner
    Mounts --> Planner
    State --> Planner
    Planner --> Audit

    Planner --> Local
    Planner --> ParLocal
    Planner --> Indexed
    Planner --> Argo

    ParLocal --> Workloads
    Indexed --> Workloads
    Argo --> Platform
    Platform --> Workloads
    Local -.-> Audit

    Mounts --> Inventory
    Mounts --> Storage
    State --> Identity
    Inventory --> Clusters

    ParLocal --> CAS
    Indexed --> CAS
    Argo --> CAS
    Mounts --> CAS
    Mounts --> Queues
    Mounts --> Tables

    Workloads --> Clusters
    Storage --> Clusters
    Identity --> Cloud
    Clusters --> Runtime
    Planner -.->|"/sys price rate, capacity"| Cloud

    classDef virtual fill:#e3f2fd,stroke:#1565c0,stroke-width:2px,color:#000
    classDef session fill:#fff3e0,stroke:#e65100,stroke-width:2px,color:#000
    classDef backend fill:#fce4ec,stroke:#ad1457,stroke-width:2px,color:#000
    classDef k8s fill:#e8f5e9,stroke:#2e7d32,stroke-width:2px,color:#000
    classDef infra fill:#f3e5f5,stroke:#6a1b9a,stroke-width:2px,color:#000

    class Terminal,Shell,Scripts,Mental virtual
    class Parser,Planner,Annot,Mounts,State,Audit session
    class Local,ParLocal,Indexed,Argo backend
    class Workloads,Storage,Identity,Platform,Inventory k8s
    class Clusters,Runtime,CAS,Queues,Tables,Cloud infra
```

The same picture reduced to the data path of one pipeline:

```
 terminal (thin client)
     │  WebSocket attach
     ▼
 ┌──────────────────────── session pod (one per user) ─────────────────────────┐
 │ parser → AST → planner ─► plan (stages, partitions, backend, contract, cost)│
 │ mount table  /dev /clusters /pvc /s3 /artifacts env table    cwd            │
 │ local backend (real binaries, real pipes)      audit stream  receipts       │
 └───────────┬───────────────────────┬───────────────────────┬─────────────────┘
             │                       │                       │
   parallel-local pod        Indexed Job (map+merge)    Argo Workflow (DAG)
   toolbox image, tmpfs      Kueue queue, podFailure-   fan-out, conditionals,
   PaSh-style split/merge    Policy, floors             multiple merges
             │                       │                       │
             └───────────────────────┴───────────────────────┘
                                     ▼
                  content-addressed artifact store (S3/GCS/MinIO)
                  id = sha256(cmd, toolbox, env, input ids, partition)
```

Platform components Convoy expects and reports through `caps`: an artifact store, Kueue, Argo Workflows, volume snapshots, a GPU device plugin or DRA, a node agent for cgroup freeze, Secrets Store CSI, OpenCost. Each verb declares what it requires, and a missing requirement fails at pre-flight with the capability's name, never at runtime with a Kubernetes error.

## Design principles

1. **Expose emulation, not illusion.** Where semantics differ from Linux, `explain` says so. Nothing is hidden behind a heuristic.
2. **Never decide from a number you do not have.** Input size is known at plan time; output size is not. Plans use the first and never the second.
3. **Local first.** Most commands are small. The fastest backend is the session itself. Pods are an escalation, not a default.
4. **The binary is the semantics.** Text tools run unchanged over partitions. Translation into engine operators is reserved for typed verbs over typed data.
5. **Detach is not destroy.** `umount`, `kill` and `rm` never delete data. Destruction has its own verbs, confirmation, and a snapshot first.
6. **Secrets are references.** A value never reaches the client. Users may use secrets they cannot read.
7. **Preemption is a stop, not a kill.** Disruption never burns retries or floors, and checkpointable processes get the grace period they need.
8. **The platform team owns the defaults.** Storage classes, queues, priority tiers, packages and audit sinks are theirs. Convoy makes them legible.
9. **Cost is part of the contract.** A band at dry-run, a column at runtime, a receipt at the end. The budget binds to the upper bound.
10. **The session is the audit source.** The API server's log is joined to it, not the other way round.

## Repository layout

```
README.md                 this file
ROADMAP.md                build order and milestones
CONTRIBUTING.md           how to propose and review a decision
LICENSE                   Apache-2.0
docs/
  README.md               index of design documents
  pipeline-compiler.md    how |, &&, xargs, for and tee compile; annotations; backends; contract
  debate-review.md        builder review of the nine research takes; cross-cutting decisions
  posix-command-map.md    all 155 POSIX utilities mapped to backing, approach, feasibility, pull
  stories.md              user stories the research missed, and abstractions still to design
  consistency-pass.md     the ADRs read together: where they disagree, and what to change
  adr/                    architecture decision records
toolbox/
  README.md               the helpers, the store layout, the merge programs and the exit test
  Dockerfile              toolbox image (init, GNU coreutils, helpers)
  annotations.yaml        the command annotation database seed
  bin/                    convoy-put, -get, -get-all; merges convoy-merge-sum-by-key, -sum, -renumber
  test/m1-exit.sh         the M1 exit test, run in the image by CI
examples/
  *.yaml                  compiled targets from the design docs, validated YAML
research/
  README.md               provenance of the research takes
  notes/                  the AI-generated takes, converted to text, kept for the record
```

## Where the design stands

| Area | State |
|---|---|
| Pipeline compiler, annotation classes, three backends, caching | Specified |
| Completion contract and exit codes | Specified |
| Signals, stdout/stderr, secrets, scheduling, cost, packages | Reviewed and corrected in `debate-review.md` |
| POSIX command map | Complete for the 155 utilities |
| Device tree and mount table | Accepted 2026-12-13 in ADR 0011 |
| Logs and queues as devices (Kafka and relatives) | Accepted 2026-12-13 in ADR 0012, drafted from a contributed review; a topic has three faces, no streaming backend; an encoded topic is read through its schema with a reader schema pinned at plan time, and text tools see JSON lines or CSV, never raw bytes (decision 10) |
| Native verbs (`explain`, `run`, `wait`, `replay`, unit, device and platform verbs) | Accepted 2026-12-13 in ADR 0013, drafted as a closed set with one seven-field shape; `explain` is the gate every creating verb passes through; eight register findings close into verb entries |
| Tables and catalogs as devices (Iceberg, Delta, Hudi, warehouses) | Accepted 2026-12-13 in ADR 0015: a read pins a snapshot so the cache cannot lie, a write is one keyed commit that may replace, warehouses are devices whose reads are priced queries |
| Assisted completion | Accepted 2026-12-13 in ADR 0014: type-directed completion from the grammar and device tree first; a model may only rank and translate, and the model is a device under `/dev/model` |
| Walkthroughs | Nine workloads exercised in `docs/walkthroughs.md`; ten gaps found, all closed by ADR amendments, flags or fields |
| User-story probes | Forty-two persona-driven probes in `docs/user-stories/`; 507 findings, 15 structural misroutes; 80 ADR amendments applied and 362 rules written into the ADRs, command map, compiler and roadmap (2026-11-09 to 2026-12-13); 20 open design items, all now drafted (identity in ADR 0016, approvals in 0017, networking in 0019, queue schemas in ADR 0012 decision 10, artifact scrub in ADR 0007 amendment 5, the developer's inner loop in ADR 0022, Terraform as the install phase of every device in ADR 0024, compute beyond Kubernetes in ADR 0025, registries in ADR 0026, notification in ADR 0027, memory domains in ADR 0028, data staging in ADR 0029, interactive work in ADR 0030, edge computers in ADR 0031, streaming inputs in ADR 0032, resident artifacts in ADR 0033, serving units in ADR 0034, checkpoints in ADR 0035, requests across units in ADR 0036, requests that wait in ADR 0037), and 44 accepted limitations remain; US-42 probed the four Draft records (0030, 0031, 0035, 0037) together and was applied 2026-12-13 |
| Mount namespace and fileserver | Reviewed; the superseding ADR moved to M5 on 2026-12-14. ADR 0011 amendment 1 (drivers come from packages), ADR 0029 (staging, `mv` across devices) and ADR 0032 (streams) already cover parts of it; how session mounts behave on object stores and volumes is still to decide |
| Identity and ownership | Accepted 2026-12-13 in ADR 0016: a session is a user with groups from the login token, rights and ownership belong to groups, each group has a service identity for unattended work, root is a group assumed with a second member's approval |
| Approvals | Accepted 2026-12-13 in ADR 0017: an approval is an object on the process created only by a policy gate, it approves a pinned plan hash, it is answered by `approve` or `deny` from another person's session, and the receipt carries it |
| Labels and admission | Accepted 2026-12-13 in ADR 0018: one `convoy.io/` label set on every object the shell writes, CEL admission as the decision, foreign objects read-only until `chown`, controller keys mapped through `caps` |
| Networking | Accepted 2026-12-13 in ADR 0019: only a unit has an address, reach is cluster, internal or public with span as a second axis, the owner grants with `--allow` and the caller declares with `--connect`, the platform owns gateways and the default-deny, the session reaches units by port-forward under the user's token |
| Session | Accepted 2026-12-13 in ADR 0020: the session is a journal in its residency's artifact store and a login with a shell per terminal; the controller writes every receipt, so losing the pod loses only local commands in flight; the client refreshes the token; hosts are designated per residency; no context object (`mount` adds, `cd` switches); `PS1` escapes for mount, namespace, identity mark and device marks from cached state |
| Node health | Accepted 2026-12-13 in ADR 0021: a fixed catalogue of probes tests GPUs, shared-filesystem clients (EFS, NFS), memory and disks on each node; a fault is attributed to a component, the node or the device by comparing peers; a versioned policy acts on clear cases and a health agent session in the controller judges the ambiguous ones with typed verdicts; a component is excluded before the node, cordons stay within a disruption budget, drain and replacement are approval requests, fencing is never automatic; new nodes are burned in before they take work |
| Infrastructure | Accepted 2026-12-13 in ADR 0024: Terraform is the install phase of every device. A device package carries a contract and a Terraform module per provider; `mknod` writes a module instance as a pull request, the platform's runner plans and applies, the plan is the `explain` an approval pins, and the outputs register the device; state is a device read under the scrub; moving a device to another provider is a new instance of the same contract |
| Compute beyond Kubernetes | Accepted 2026-12-13 in ADR 0025: a computer is a device under `/dev/compute/`, and a Kubernetes cluster is one kind beside Slurm, functions, batch services and VM pools; each kind has a driver that fills one contract (stage shapes, states, exit codes, signals, stderr, image formats, bounds, preemption, identity, price model, queue estimate, enforcement, operator, sinks); placement filters every mounted computer by residency, `caps` and bounds, then locality, and ranks by cost and estimated start; there is no federated computer, and regions stay in the path |
| Registries | Accepted 2026-12-13 in ADR 0026: OCI registries are devices under `/dev/registry/` (registries, pull-through caches, site mirrors, the held registry); repositories are directories, digests are files, tags are symbolic links and signatures, SBOMs, attestations and scans are files beside their digest; every tag is resolved once at plan time and digests are what everything records; `cp` promotes with referrers, nothing in use can be deleted or expired, pulls are as the pod's group, and each cluster reports whether it enforces signatures |
| Notification | Accepted 2026-12-13 in ADR 0027: Convoy tells a group about its own objects (approval requests, failures, degraded runs, budgets, expiries, disconnections, health actions) through channels the platform already has, as devices under `/dev/notify/`; a group's route maps `page`, `notify` and `digest` to channels and the incident tool keeps the schedules; events roll up per process tree, messages are pointers to objects with no output in them, a failed delivery is itself an event, and Convoy never alerts on telemetry |
| Memory | Accepted 2026-12-13 in ADR 0028: memory has a distance (`local`, `coherent`, `rdma`, `network`, another computer) that every computer reports in `/sys/compute/<id>/mem/` with its tiers and domains; shared memory exists only in domains the hardware provides, such as an NVLink rack, and `--domain=<kind>` claims one whole, never split across domains and never inherited; capacity is the largest healthy free domain; a claim drains and device memory is cleared before another group; in-memory caches and stores are volatile devices under `/dev/shm/`; nothing is shared across computers, where data moves by copy |
| Data staging | Accepted 2026-12-13 in ADR 0029: every computer reports its file systems (scratch, project, ephemeral, linked to an object store, HDFS) with quota, purge, residency and isolation, and what its tasks can reach; the planner reads inputs in place where it can and stages them where it must or where a copy is cheaper, and says why; stage-in and stage-out are steps of the stage, from a pinned source by content id, resumable and verified; a stage succeeds only when its outputs arrive; staged copies and per-process file systems belong to the process and end with it; staging is priced, and quotas shared outside Convoy are asked for |
| Interactive work | Accepted 2026-12-13 in ADR 0030: `interactive` is a process class beside stages and units, compiled per computer (a pod with a terminal or a browser application, `salloc` and `srun --pty`, a VM; none on functions and batch); `run -it` opens a terminal and `run -it --app=jupyter` a notebook, reached only through the session and the gateway with the platform login, others by the owner's grant; it ends when nobody is attached or when what it holds is idle, every end is warned, and open notebooks are saved; it gets the smallest GPU share near its data; what it reads is recorded and what it writes is marked `interactive` and cannot be released until a batch stage reproduces it |
| Edge computers | Accepted 2026-12-13 in ADR 0031: devices with no API (a ship's server, a camera box, a solar buoy) are computers of kind `edge` that pull their desired state when they connect, through their fleet manager or Convoy's own agent; contact (last, expected next, link classes and prices) is in the contract and out of contact is a normal state; a rollout over a fleet reports each device as pending, running, done on the device, delivered or silent; the only copy on a device is stated and kept until delivered; transfers pick a link and move only changed layers; signals arrive at contact and a stop on board wins; device identities last the voyage |
| Streaming inputs | Accepted 2026-12-13 in ADR 0032: an input too large to stage is `streamed`, the third choice beside in place and staged; a stream reads a manifest of the store's version ids, pinned for the run, through a window device of the process that is keyed by content id and removed at the end; placement checks that the source, link and relays can feed the stage at the rate it needs; the stream is partitioned across the process tree with a pinned seed, its position is in every checkpoint, and what it read is counted against the floor; the controller keeps its credential; it is priced per epoch, and reading another group's store above a share needs its approval |
| GPU-memory handoff | Accepted 2026-12-13 in ADR 0033: an artifact may stay `resident` in one memory domain's GPU memory between stages of one process tree or one group, under the content id it would have in the store, when it fits the domain; a holder publishes it through the toolbox into the artifact index, never a ConfigMap, and it is immutable with a declared layout checked at import; importers are in the holder's tree or group with a grant and are placed in its domain, and anyone else reads a priced copy; a holder that ends is `holding`, priced against staging and approved beyond a period, and writes the artifact out before release; a lost part is `EIO`, a preemption notice writes out what fits, and a restricted artifact ties the domain's scrub to itself |
| Model serving | Accepted 2026-12-13 in ADR 0034: a unit whose executable declares `serve:` is a serving unit; its weights are pinned by content id and cached on each node, never fetched by the server; a replica is routed only after it answers a declared prompt; the autoscaler alone sets the replica count, within a range `scale` writes as intent; reloads and releases keep capacity above load; cold starts are estimated and the minimum replicas priced; replicas spill to other computers in the residency, and the gateway sheds load by caller priority; a multi-GPU replica is a gang that leaves the route when a member fails; callers are metered at the gateway, charged in their own budgets and asked before the weights change; prefix, offloaded and response caches are partitioned by calling group |
| Checkpoints | Accepted 2026-12-13 in ADR 0035: a checkpoint is an object of the process, made of shards stored by content id and a manifest of their ids, steps, ranks and layout, committed by writing the manifest last, never by a rename; it is written to the computer's fastest tier first and drained to the durable store, shown `local`, `staged` or `durable`; a restart restores the newest committed checkpoint that verifies, from the nearest verified copy, and reshards only where the format declares it can; a failed commit is an event and an old last commit degrades the run; retention is `--checkpoint-keep` in the contract, readers pin, and promotion makes an artifact; checkpoints carry their data's class and residency, are not inherited, and their stalls and storage are priced |
| Agent requests | Accepted 2026-12-13 in ADR 0036: a request is an object the gateway creates and carries in a header across every unit and model device it calls, with its tree of calls, versions and prices under its root unit; it carries the remaining budget, deadline, user, class and residency, so a called agent stops at the caller's deadline; it has a budget, a bounded depth and no cycles, and cancelling it cancels its calls; tool calls act as the request's user within the agent's rights, with idempotency keys for writes; routing and prompts are released, fallbacks are declared and degrade the request; model endpoints carry residency; conversations pin their model versions and own their memory; traces and cached answers keep the class and user scope of their data |
| Waiting requests | Accepted 2026-12-13 in ADR 0037: a request that waits on a batch, a person or an outside event is suspended and held in the controller's journal, its caller answered 202 with a status path; each wait has an id and a declared deadline its children inherit; waiting holds no replica and is priced as storage; it resumes on any replica in its residency under the release it began under, with a delegation re-exchanged under the user's current rights, never as the agent; inputs are read again before writes and writes keep their idempotency keys; approvals are ADR 0017 objects with an independent approver; waiting state keeps its class and ends with the request |
| Consistency across the ADRs | Read together on 2026-12-12 in `docs/consistency-pass.md`: 60 disagreements found; 37 fixes applied on 2026-12-12 across 29 ADRs, each marked inline, exit codes decided (running out of time or budget is 2, a refusal or denial 3), flags decided (ADR 0013 holds the flags of its own verbs, every other verb's flags live in its ADR and the command map indexes them; `--on` is the one pin), content id decided (an artifact id names the recipe, a content id the bytes), data class decided (one class with a retention and a handling, ADR 0006 amendment 3), credentials decided (agent sessions are started under a service identity, never logged in; an attach grant may name a user), approval answer surfaces decided (session, `act=approve` channel, or an app screen under the approver's own token), and the 12 single entries decided 2026-12-13 (one placement rule, `pause` is a framework checkpoint and a release, `nohup <pid>` promotes a request's child, `--retain` keeps a read and `rm --copy-held` a broker's ranges, kinds and roles are views, every unaccepted ADR is Draft), none open; all 37 ADRs accepted 2026-12-13 (17 once no open entry named them, 16 once the last entries were decided, and 0030, 0031, 0035, 0037 once US-42 had probed them) |
| Telemetry | Accepted 2026-12-13 in ADR 0023: metrics, logs and traces are devices (`/dev/metrics`, `/dev/logs`, `/dev/traces`) over the platform's own stores; a read is a selector path over a required range, cached only when the data is settled; an absent or stale series is `unknown`, never zero; conditions such as `wait --slo` name their query; queries are priced and capped before they run; tenancy and residency are the store's; Convoy never scrapes, alerts or draws |
| Inner loop | Accepted 2026-12-13 in ADR 0022: the laptop lends a working tree to the session as read-only snapshots over the attach channel, filtered and scrubbed on the laptop; the cluster builds images from snapshots with `image-build` (`provenance: session`, the pool's architectures); a dev unit runs the snapshot in test with `--like` (production's policy), `--follow` (hot reload) and `--debug` (the editor's debugger through `attach -L`); secrets and inbound traffic never reach the laptop |
| Code | None |

## Prior art

PaSh and DiSh (MIT/UPenn), POSH (Stanford), Hadoop Streaming, Plan 9, Slurm, Modal, Dagger, Argo Workflows, Kueue, Nushell, k9s. The design documents cite each where it applies.

## Contributing

Read [CONTRIBUTING.md](CONTRIBUTING.md). The short version: propose changes as decision records, and any claim about Kubernetes behaviour must name the version it holds for.

## License

Apache License 2.0. See [LICENSE](LICENSE).
