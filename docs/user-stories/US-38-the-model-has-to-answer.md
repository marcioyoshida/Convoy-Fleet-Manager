# US-38 · The model has to answer: serving a large language model to other teams, with a latency target and a GPU bill

| Field | Value |
|---|---|
| Primary persona | ML |
| Secondary personas | AI, SRE, FIN, SEC, PE |
| Workload class | inference serving: a 70-billion-parameter model served as a unit of 8 to 40 replicas of 4 H100 GPUs each, behind an internal endpoint that three groups call; autoscaled on load, scaled to zero at night, rolled to a fine-tuned version by canary; a 400-billion-parameter mixture-of-experts model served from one NVLink rack; ADR 0013 decision 7 says how a unit is scaled and released, ADR 0019 how it is reached, ADR 0023 decision 5 how its `slo:` is read |
| Walkthrough | written against [ADR 0013](../adr/0013-native-verbs-have-one-shape.md) decision 7, [ADR 0019](../adr/0019-a-unit-has-an-address-reach-is-a-grant.md) decisions 2, 3, 4 and 10, [ADR 0023](../adr/0023-telemetry-is-a-device-the-shell-reads.md) decision 5, [ADR 0010](../adr/0010-platform-defaults-and-two-package-tiers.md) amendment 1, [ADR 0008](../adr/0008-signal-routing.md) amendment 2, [ADR 0026](../adr/0026-a-registry-is-a-device-a-tag-is-a-name-for-a-digest.md) decisions 4 and 6, [ADR 0029](../adr/0029-a-computers-file-systems-are-in-its-contract-staging-is-a-planned-copy.md) decision 5, [ADR 0028](../adr/0028-memory-has-a-distance-and-a-domain-is-claimed-whole.md) decisions 3 and 9, [ADR 0033](../adr/0033-a-resident-artifact-is-held-in-a-domain-and-written-out-before-it-goes.md) decision 1, [ADR 0004](../adr/0004-completion-contract-and-exit-codes.md) amendment 3, [ADR 0025](../adr/0025-a-computer-is-a-device-kubernetes-is-one-driver.md) decision 4, and the command map rows for `ps`, `scale` and `kill`; it follows US-37 |
| Gaps already closed there | G3 (release through GitOps), G6 (stateful scale-down) |
| Milestones needed | M3, M4, M6, M7, M8, M11 |
| Findings in this document | L38.1 – L38.19 |

## 1. Story

**As an** ML engineer who serves the company's language model to other teams, **I want** to run it as one unit that scales with its load, rolls to a new version safely, answers within its latency target and costs nothing at night, **so that** the teams calling it get answers, not timeouts, and so that whatever runs it also says where its weights come from, who pays for each token, what its caches hold and whose prompts they hold.

**Context.** After US-37 the platform runs ADRs 0001 to 0033. A unit (`run --unit`, ADR 0013 decision 7) is a long-running process with an address (ADR 0019); `scale` sets its replicas, `release --canary` shifts route weights and evaluates `slo:` conditions (ADR 0023 decision 5), `kill -HUP` reloads it, and under GitOps all three are written as intent (ADR 0010 amendment 1). US-04 served a small model from a notebook and closed with an idle timeout (L4.3). Nothing in Convoy describes a unit whose replicas each load 140 GB of weights before they can answer, hold a key-value cache of other people's prompts in GPU memory, and are paid for by the GPU-hour while their callers think in tokens.

## 2. Actors and identities

| Role | Who | Identity Convoy sees | Notes |
|---|---|---|---|
| Serves the model | `tomas` | user `tomas`, group `assist` | owns the unit `assist-70b` |
| Calls it from an agent | `lena` | user `lena`, group `support` | the customer-support agent, 70 % of the tokens |
| Calls it for contract review | `legal` | group `legal` | prompts carry contract text, `class=restricted` |
| Calls it for search | `search` | group `search` | |
| On call for the endpoint | `oskar` | user `oskar`, group `sre` | |
| Owns the data's class | `amara` | user `amara`, group `security` | |
| Manages the `assist` namespace | Argo CD | `svc:platform` | the unit's manifest is in Git |
| Pays | FinOps | group `finops` | |

## 3. Preconditions

- **Capabilities** (`caps`): on `h100-a` (Kubernetes): 64 H100 GPUs in nodes of 8, a gateway with `expose --internal`, an autoscaler package (`keda`), the serving package (`vllm`); on `gpucloud-b` (a GPU cloud computer, ADR 0025): 48 H100 GPUs in the same residency, priced per GPU-hour; on `gb200`: rack `nvl-a`, `domain:nvlink`.
- **Packages**: the inference server image `vllm` pinned by digest; a model registry exposed as an OCI registry device (ADR 0026); the platform toolbox.
- **Platform defaults** `explain` must print: for a serving unit, where its weights come from and their content id, how long a replica takes to load before it answers, what memory is left for the key-value cache, the replica range and the metric it scales on, the price of the minimum replicas and of a cold start, who may call it and at what price per token, and what its caches hold.

## 4. Main path

```bash
# Monday 09:00 · tomas, group assist
$ run --unit assist-70b --gpu=4 --replicas=8 vllm serve /models/assist-70b:latest --tensor-parallel=4
#  there is no serving unit: Convoy sees a Deployment of 8 pods; nothing says what loading,
#  readiness, the cache or a token means                                                         (L38.1)
#  the server pulls the weights itself from a public hub at startup, by name, unpinned          (L38.10)
#  each replica reports Ready when its HTTP port opens; the weights take 9 minutes to load;
#  the gateway sends a quarter of the traffic to replicas that answer 503                       (L38.8)

# 11:00 · lena's agent goes live for 4 000 support agents; the queue grows
$ scale assist-70b 24
#  Argo CD resets the replicas to 8 from Git; the autoscaler sets 16; three writers fight       (L38.2)
#  the autoscaler asks for 40 replicas; h100-a has 22 free GPUs; 18 replicas stay Pending
#  forever while gpucloud-b sits idle; p95 latency goes from 0.8 s to 41 s                      (L38.9)
#  the new replicas preempt yuki's training run, which loses six hours since its checkpoint     (L38.16)
#  lena's agent made 2.1 million calls; its process budget shows $0 because calls to an
#  internal unit are free from the caller's side                                               (L38.13)

# 13:00 · legal starts sending contracts
#  the server shares cached prompt prefixes across every caller; a search caller's latency
#  shows when a legal prompt prefix is cached                                                    (L38.5)
#  the server offloads the key-value cache to host memory and local disk; contract text stays
#  on six nodes' disks after the replicas end                                                   (L38.12)

# Tuesday · tomas releases a fine-tuned version
$ kill -HUP assist-70b
#  a rolling restart of 24 replicas, each 9 minutes cold; capacity halves at noon               (L38.3)
$ release assist-70b /models/assist-70b@sha256:9c1… --canary=10
#  the gateway's response cache is keyed by prompt only; it serves version 1's answers for a
#  day, including answers sampled at temperature 0.7                                           (L38.7)
#  lena's evaluation suite regresses 6 points on version 2; nobody asked support              (L38.11)

# Tuesday night · the autoscaler scales to zero at 3 requests an hour
#  the first request at 06:00 waits 9 minutes and times out                                     (L38.14)
#  24 cached weight volumes of 140 GB stay bound with no replica                                 (L38.4)

# End of the month
$ cost assist-70b
#  $61 000 of GPU-hours charged to assist; support used 70 % of the tokens; the token counts
#  are the server's own; 38 % of the GPU-hours were idle minimum replicas                       (L38.6)

# The 400B mixture-of-experts model on nvl-a
$ run --unit assist-400b --gpu=16 --domain=nvlink vllm serve /models/assist-400b@sha256:41e…
#  one replica spans 16 GPUs; one GPU has an XID; the replica keeps answering from 15 with
#  garbage from one expert, and stays in the route                                              (L38.15)
#  tomas asks for continuous batching, paged attention and speculative decoding to be tuned
#  per caller; Convoy sees none of them                                                          (L38.18)
#  oskar asks Convoy to guarantee 0.8 s p95 through Monday's spike                              (L38.19)
#  the platform team asks why `scale` takes one number for a unit that scales on load          (L38.17)
```

| Step | Convoy object | Kubernetes or framework object | Where the state lives |
|---|---|---|---|
| the model's replicas | a unit | a Deployment, its pods, a KEDA `ScaledObject` | the API server, Git, the autoscaler |
| the weights | none | files the server downloads | the pod's disk, a public hub |
| the key-value cache | none | blocks in GPU memory, offloaded to host memory and disk | the server's processes, node disks |
| the response cache | none | a gateway plugin's store | the gateway |
| the token counts | none | the server's metrics | the server's own counters |

## 5. Abstraction coverage

| # | Aspect | Touched | How this story uses it | What to verify |
|---|---|---|---|---|
| A1 | Pipe: staged artifact, content id, cache | ● | weights by content id (L38.10); a response cache that serves an old version (L38.7) | AC-38.7, AC-38.10 |
| A2 | Command: class, annotation, executable fields | ● | readiness by answer, load time, `slo:` (L38.8, L38.14) | AC-38.8 |
| A3 | Session: mount table, env, cwd, attach and detach | ○ | `scale` and `kill -HUP` from the session (L38.2, L38.3) | AC-38.3 |
| A4 | Backend selection | ● | replicas Pending on one computer while another is idle (L38.9) | AC-38.9 |
| A5 | Completion contract | ● | the caller's budget does not see tokens (L38.13) | AC-38.13 |
| A6 | Device tree | ○ | the key-value offload device (L38.12) | AC-38.12 |
| A7 | Signals and lifecycle | ● | `kill -HUP` cuts capacity (L38.3); serving preempts training (L38.16) | AC-38.3, AC-38.16 |
| A8 | Secrets as references | ○ | the caller's identity at the gateway (L38.13) | |
| A9 | Cost | ● | idle minimum replicas, self-reported tokens, chargeback by caller (L38.6) | AC-38.6 |
| A10 | Identity and authorization | ● | prefix sharing across groups (L38.5); a release that callers did not see (L38.11) | AC-38.5, AC-38.11 |
| A11 | Platform defaults and `caps` | ● | `cold_start_max`, `serve_queue_max`, `idle_replicas_max` | AC-38.14 |
| A12 | Storage | ● | weight caches left bound (L38.4); key-value cache on disk (L38.12) | AC-38.4, AC-38.12 |
| A13 | Networking | ● | traffic to replicas that cannot answer (L38.8); load shed at the gateway (L38.9) | AC-38.8 |
| A14 | Time and queueing | ● | a 9-minute cold start (L38.14); a request queue at the gateway | AC-38.14 |
| A15 | Audit, receipts, retention and `replay` | ● | which weights answered (L38.10); which version a cached answer came from (L38.7) | AC-38.7 |
| A16 | Durability | ○ | replicas hold no state but their caches (L38.4) | |

## 6. Loophole probes

| # | Probe | Question for this story | Design answer | Finding |
|---|---|---|---|---|
| P1 | Imperative verb, declarative owner | `scale` on a unit that Git and an autoscaler also set | ADR 0010 amendment 1: managed objects are intent | **L38.2** |
| P2 | POSIX semantics that cannot hold | `kill -HUP` on a unit whose replicas take 9 minutes to come back | ADR 0008 amendment 2: HUP is reload | **L38.3** |
| P3 | Orphaned or lost state | weight volumes left bound after scale to zero | ADR 0006: volumes retained on scale-down | **L38.4** |
| P4 | Identity leak or escalation | a prompt prefix cache shared across calling groups | ADR 0019 decision 3: reach is a grant to a group | **L38.5** |
| P5 | Invisible cost | idle minimum replicas, tokens counted by the server, one group paying for all | ADR 0019 decision 10 prices exposure, not use | **L38.6** |
| P6 | Lying cache | a response cache keyed by prompt only, across versions and sampling | ADR 0001 amendment 1: non-deterministic results are not cached | **L38.7** |
| P7 | Silent failure | replicas Ready before the weights are loaded | ADR 0023 decision 5: `slo:` conditions | **L38.8** |
| P8 | Partial fleet | replicas Pending on one computer while another in the residency is idle | ADR 0025 decision 4: placement across computers | **L38.9** |
| P9 | Created elsewhere | weights pulled from a public hub by the server, by name | ADR 0026 decision 4: names resolve to digests at plan time | **L38.10** |
| P10 | Multi-party action | a new model version that callers in other groups depend on | ADR 0019 decision 3: callers are granted reach | **L38.11** |
| P11 | Data at rest | key-value cache offloaded to host memory and node disks | ADR 0028 decision 9: `/dev/shm` stores are volatile | **L38.12** |
| P12 | Process-tree inheritance | an agent's calls to an internal model outside its budget | ADR 0004 amendment 3: the contract is inherited | **L38.13** |

Seven more questions without a probe: is there a serving unit at all (**L38.1**, open); what does a cold start cost the first caller (**L38.14**, rule); what is a replica that spans 16 GPUs when one fails (**L38.15**, rule); who wins between new replicas and a training run (**L38.16**, rule); should `scale` take a range for a unit that scales on load (**L38.17**, amend); does Convoy tune the server's batching and attention (**L38.18**, accepted); and can Convoy guarantee a latency target through a spike (**L38.19**, accepted).

## 7. Failure matrix

| Failure | Detected by | Exit | Receipt says | Recovery verb |
|---|---|---|---|---|
| replica up, weights not loaded | the readiness answer (L38.8) | none; no traffic to it | load time per replica | none |
| replicas cannot be placed on the unit's computer | placement (L38.9) | none; placed on another computer in the residency, or load shed | where each replica runs and its price | `scale`, or a wider range |
| `kill -HUP` would cut capacity below load | plan (L38.3) | 3 | the capacity left and the `release` spelling | `release --canary` |
| a member of a multi-GPU replica fails | the node agent (L38.15) | none; replica out of the route | the replica, the member, the time out | replaced by the autoscaler |
| a caller's token budget is spent | the gateway (L38.13) | 429 to that caller; its process exits 1 at its floor | tokens and price per caller | raise the budget |
| a release regresses a caller's evaluation | the caller's gate (L38.11) | 3 for the release | the caller, the suite, the scores | fix, or approval by the caller |
| cold start longer than `cold_start_max` | plan (L38.14) | none; `explain` warns | the estimate and the minimum that avoids it | `scale` with a minimum |

## 8. Acceptance criteria

- **AC-38.2** Given a unit whose replicas an autoscaler sets, then its replica range and scaling metric are the unit's declared policy, compiled to the autoscaler and written as intent under GitOps; `scale` changes the range, never the replica count the autoscaler owns, and `ps` names the one owner of the count.
- **AC-38.3** Given `kill -HUP` or a release on a unit whose replicas declare a load time, then replicas are replaced in batches that keep the ready capacity above the observed load; a reload that cannot is refused with exit 3 and the `release --canary` spelling.
- **AC-38.4** Given a serving unit, then cached weights are cache entries by content id on the computer's file system (ADR 0029 decision 5), shared by the replicas on a node and purged by its policy; scale to zero leaves no volume bound per replica, and the receipt says what was kept and its price.
- **AC-38.5** Given a server that caches prompt prefixes, then the cache is partitioned by calling group; a prefix cached for one group is never served to, or measurable by, another.
- **AC-38.6** Given a serving unit, then tokens are metered at the gateway per calling group, not from the server's own counters; the receipt reports the price per thousand tokens, the idle share of the minimum replicas, and the split of cost by caller; `explain` compares the minimum replicas with the price of cold starts.
- **AC-38.7** Given a response cache in front of a unit, then its key includes the weights' content id, the server's digest and the sampling parameters; responses sampled above temperature 0 are not cached unless the unit declares them cacheable; a release invalidates entries of the old version.
- **AC-38.8** Given a serving unit, then a replica receives traffic only after its readiness check answers a declared prompt with the expected tokens from weights of the planned content id; `ps` shows `loading` with the time so far until then.
- **AC-38.9** Given replicas that cannot be placed on the unit's computer, then placement uses other computers within the unit's residency and reach, priced, under ADR 0025 decision 4; where none can hold them, the gateway sheds load by caller priority with 429 and `Retry-After`; `ps` shows unplaced replicas and the reason.
- **AC-38.10** Given a serving unit, then its weights are an artifact pinned by content id or digest in the plan, from a registry or the artifact store; a server that fetches weights from elsewhere is refused by its egress; `explain` and the receipt name the weights that answered.
- **AC-38.11** Given a unit that other groups call, then a release that changes its weights' content id raises an event to every calling group, and where a caller declares an evaluation gate, the release waits for it, or for that group's approval.
- **AC-38.12** Given a key-value cache offloaded beyond GPU memory, then it lives on a device of the replica that carries the class of its callers' data, is encrypted for `class=restricted`, is never shared across groups, and is removed when the replica ends.
- **AC-38.13** Given a process that calls an internal serving unit, then its calls count in that process's token budget at the unit's price per token, under its inherited contract; above its budget the gateway answers 429 to that caller only.
- **AC-38.14** Given a serving unit, then `explain` estimates a replica's cold start from the weights' size, the computer's staging rate and the measured load time, warns above `cold_start_max`, and states the minimum replicas that avoid it; requests during a cold start wait in the gateway up to `serve_queue_max`, then get 503 with `Retry-After`.
- **AC-38.15** Given a replica that spans several accelerators, then it is placed and scaled whole, as a gang in one node or domain; a replica that loses any member leaves the route until it is replaced, and the receipt says so.
- **AC-38.16** Given new replicas of a unit and a running batch process on the same computer, then the replicas preempt it only at the priority their `serve: priority=` allows, with the batch process's notice and checkpoint under ADR 0008; the unit's minimum replicas are reserved capacity priced to the unit.
- **AC-38.17** Given `scale`, then it accepts a range and a metric for a unit that scales on load (`scale <unit> <min>..<max> --metric=<metric>:<target>`; flag renamed from `--on=` 2026-12-12, consistency pass D1), writing the autoscaler's bounds as intent; `scale <unit> <n>` on such a unit sets both bounds to `n`, and `explain` says so.

## 9. Persona lenses

- **ML**: wants weights by content id, readiness by an answer, and a reload that never halves capacity at noon.
- **AI**: wants the tokens an agent spends on the internal model in the agent's budget, and to be asked before the model under the agent changes.
- **SRE**: wants one owner of the replica count, replicas placed where capacity is, and a failed GPU taking its replica out of the route.
- **FIN**: wants the cost per thousand tokens, the idle minimum replicas, and the bill split by the groups that called.
- **SEC**: wants no prompt prefix shared across groups, and contract text not left on node disks.
- **PE**: wants `scale` and `release` to mean one thing on units that load for minutes and scale on load.

## 10. Findings

| Id | Probe | Finding | Proposed disposition | Touches |
|---|---|---|---|---|
| L38.1 | none | Serving a model has no design. A unit has replicas, an address and `slo:` conditions, but nothing describes a replica that must load 140 GB of weights before it answers, holds a key-value cache of its callers' prompts, scales on queued requests and tokens rather than CPU, is paid for by the GPU-hour while its callers spend tokens, or spans 16 GPUs of one domain; and nothing says whether weights in GPU memory are the process's own or a resident artifact (ADR 0033). | **open** (drafted 2026-12-11 in [ADR 0034](../adr/0034-a-serving-unit-loads-pinned-weights-answers-before-it-is-routed-and-is-metered-per-caller.md): serving is a unit whose executable declares `serve:`; weights are a pinned artifact cached on the node by content id; a replica moves `loading`, `ready`, `draining`, `ended` and is routed only after it answers a declared prompt; the autoscaler is the one owner of the count, with a range and a metric; reloads and releases keep capacity above load; cold starts are estimated and the minimum is priced; replicas are placed across computers in the residency and load is shed by priority; a multi-accelerator replica is a gang; callers are metered at the gateway, in their own budgets, and gate releases; caches are partitioned by calling group). The record asked for: a serving unit class with weights as a pinned artifact, a load phase and readiness by answer, a key-value cache as memory of the replica scoped by caller group, scaling on a declared load metric with a range, cold-start estimates and scale to zero, placement across computers within residency, metering of tokens per caller at the gateway, and multi-accelerator replicas as gangs | ADR 0013 d7; ADR 0019; ADR 0023 d5; ADR 0028 d3; ADR 0033 d1 |
| L38.2 | P1 | `scale assist-70b 24` fought Argo CD, which reset 8 from Git, and the autoscaler, which set 16. | **rule** (applied: ADR 0034 rules; ADR 0010 rules; ADR 0013 rules; command map): a unit's replica count has one owner; a unit that scales on load declares its range and metric, compiled to the autoscaler and written as intent under GitOps; `scale` changes the range, and `ps` names the owner of the count | ADR 0010 a1; ADR 0013 d7 |
| L38.3 | P2 | `kill -HUP` restarted 24 replicas in rolling order, each 9 minutes cold, and capacity halved at noon. | **rule** (applied: ADR 0034 rules; ADR 0008 rules; ADR 0013 rules; command map): a unit whose replicas declare a load time is reloaded and released in batches that keep ready capacity above the observed load; a `kill -HUP` that cannot is refused with exit 3 and the `release --canary` spelling | ADR 0008 a2; ADR 0013 d7 |
| L38.4 | P3 | After scale to zero, 24 cached weight volumes of 140 GB stayed bound with no replica. | **rule** (applied: ADR 0034 rules; ADR 0029 rules; ADR 0006 rules): cached weights are cache entries by content id on the computer's file system, shared by the replicas on a node and purged by its policy; scale to zero leaves no volume bound per replica, and the receipt says what was kept and its price | ADR 0029 d5; ADR 0006 |
| L38.5 | P4 | The server shared cached prompt prefixes across callers, and a `search` caller could time `legal`'s prompts. | **rule** (applied: ADR 0034 rules; ADR 0019 rules; ADR 0016 rules): a prompt prefix cache is partitioned by calling group (the server's cache salt set from the caller's group at the gateway); a prefix cached for one group is never served to, or measurable by, another | ADR 0019 d3; ADR 0016 d2 |
| L38.6 | P5 | $61 000 of GPU-hours went to `assist` alone; `support` used 70 % of the tokens; the counts were the server's own; 38 % of the hours were idle minimum replicas. | **rule** (applied: ADR 0034 rules; ADR 0019 rules; ADR 0023 rules; ADR 0010 rules; command map): tokens are metered at the gateway per calling group, not from the server's counters; the receipt reports the price per thousand tokens, the idle share of the minimum replicas and the cost split by caller; `explain` compares the minimum with the price of cold starts | ADR 0019 d10; ADR 0023; ADR 0010 |
| L38.7 | P6 | The gateway's response cache, keyed by prompt only, served version 1's answers for a day, including answers sampled at temperature 0.7. | **rule** (applied: ADR 0034 rules; ADR 0001 rules; ADR 0013 rules): a response cache key includes the weights' content id, the server's digest and the sampling parameters; answers sampled above temperature 0 are not cached unless the unit declares them cacheable; a release invalidates the old version's entries | ADR 0001 a1; ADR 0013 d7 |
| L38.8 | P7 | Replicas reported Ready when their HTTP port opened; the weights took 9 minutes; a quarter of the traffic got 503. | **rule** (applied: ADR 0034 rules; ADR 0023 rules; ADR 0019 rules; command map): a replica gets traffic only after its readiness check answers a declared prompt with the expected tokens from weights of the planned content id; until then `ps` shows `loading` and the time so far | ADR 0023 d5; ADR 0019 d9 |
| L38.9 | P8 | 18 replicas stayed Pending on `h100-a` while `gpucloud-b` in the same residency sat idle, and p95 latency went to 41 s. | **rule** (applied: ADR 0034 rules; ADR 0025 rules; ADR 0019 rules; command map): replicas that cannot be placed on the unit's computer are placed on other computers in its residency and reach, priced, under ADR 0025 decision 4; where none can hold them, the gateway sheds load by caller priority with 429 and `Retry-After`; `ps` shows unplaced replicas and the reason | ADR 0025 d4; ADR 0019 d2 |
| L38.10 | P9 | The server pulled its weights by name from a public hub at startup, unpinned. | **rule** (applied: ADR 0034 rules; ADR 0026 rules; ADR 0019 rules): a serving unit's weights are an artifact pinned by content id or digest in the plan, from a registry device or the artifact store; a server that fetches weights from elsewhere is refused by its egress; `explain` and the receipt name the weights that answered | ADR 0026 d4, d10; ADR 0019 d4 |
| L38.11 | P10 | A fine-tuned version regressed `support`'s evaluation by 6 points, and nobody asked `support`. | **rule** (applied: ADR 0034 rules; ADR 0027 rules; ADR 0017 rules; ADR 0019 rules): a release that changes the weights' content id of a unit other groups call raises an event to each calling group; a caller may declare an evaluation gate, and the release waits for it or for that group's approval | ADR 0027 d3; ADR 0017 d2; ADR 0019 d3 |
| L38.12 | P11 | The key-value cache, offloaded to host memory and local disk, left contract text on six nodes' disks. | **rule** (applied: ADR 0034 rules; ADR 0028 rules; ADR 0011 rules; ADR 0007 rules): a key-value cache offloaded beyond GPU memory lives on a device of the replica that carries the class of its callers' data, is encrypted for `class=restricted`, is never shared across groups, and is removed when the replica ends | ADR 0028 d9; ADR 0011 a3; ADR 0007 a2 |
| L38.13 | P12 | `lena`'s agent made 2.1 million calls to the internal model, and its process budget showed $0. | **rule** (applied: ADR 0034 rules; ADR 0004 rules; ADR 0019 rules): calls from a process to an internal serving unit count in that process's token budget at the unit's price per token, under its inherited contract; above its budget the gateway answers 429 to that caller only | ADR 0004 a3; ADR 0019 d3 |
| L38.14 | none | Scaled to zero overnight, the first request at 06:00 waited 9 minutes and timed out. | **rule** (applied: ADR 0034 rules; ADR 0029 rules; ADR 0010 rules; command map): `explain` estimates a cold start from the weights' size, the staging rate and the measured load time, warns above `cold_start_max` and states the minimum that avoids it; requests during a cold start wait at the gateway up to `serve_queue_max`, then get 503 with `Retry-After` | ADR 0029 d2; ADR 0010 |
| L38.15 | none | A 16-GPU replica lost one GPU and kept answering with one expert's garbage, still in the route. | **rule** (applied: ADR 0034 rules; ADR 0028 rules; ADR 0021 rules; ADR 0004 rules): a replica that spans several accelerators is placed and scaled whole as a gang in one node or domain; a replica that loses a member leaves the route until replaced, and the receipt says so | ADR 0028 d3; ADR 0021 d4; ADR 0004 a1 |
| L38.16 | none | New replicas preempted `yuki`'s training, which lost six hours since its checkpoint. | **rule** (applied: ADR 0034 rules; ADR 0008 rules; ADR 0028 rules; ADR 0010 rules): replicas preempt batch work only at the priority their `serve: priority=` allows, with the batch process's notice and checkpoint under ADR 0008; the unit's minimum replicas are reserved capacity priced to the unit | ADR 0008; ADR 0028 d8; ADR 0010 |
| L38.17 | none | `scale` takes one number, and the unit scales on load between two. | **amend** (applied: ADR 0013 d7 revised) ADR 0013 decision 7: `scale` gains a range form, `scale <unit> <min>..<max> [--metric=<metric>:<target>]` (renamed from `--on=` 2026-12-12, consistency pass D1), writing the autoscaler's bounds as intent; `scale <unit> <n>` on a unit that scales on load sets both bounds to `n`, and `explain` says so | ADR 0013 d7 |
| L38.18 | none | Continuous batching, paged attention and speculative decoding are inside the server. | **accepted**: Convoy places, scales, meters and routes; it does not schedule requests or tune memory inside an inference server | ADR 0028 d9 (L32.11); L37.19 |
| L38.19 | none | Convoy cannot guarantee a latency target through a spike faster than a cold start. | **accepted**: `slo:` is measured, reported and gates releases; under a spike Convoy places, scales and sheds load, and `explain` says how long scaling takes | ADR 0023 d5 |
