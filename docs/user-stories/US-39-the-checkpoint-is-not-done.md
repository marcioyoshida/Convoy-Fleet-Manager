# US-39 · The checkpoint is not done: a training run whose checkpoints are too large to write in the time it has

| Field | Value |
|---|---|
| Primary persona | ML |
| Secondary personas | SRE, FIN, SEC, PE, DS |
| Workload class | checkpointing at scale: a 512-GPU gang trains a 400-billion-parameter model for six weeks and writes a 5.6 TB checkpoint in 512 shards every 30 minutes, to a parallel file system on the computer and an object store in the residency; an evaluation team reads checkpoints as they land; ADR 0004 amendment 1 restarts a gang "from the last good checkpoint", and nothing says what makes one good |
| Walkthrough | written against [ADR 0004](../adr/0004-completion-contract-and-exit-codes.md) amendments 1, 2 and 3, [ADR 0008](../adr/0008-signal-routing.md) (preemption and `checkpoint_seconds`), [ADR 0001](../adr/0001-pipe-is-a-staged-artifact.md) and its amendment 2, [ADR 0029](../adr/0029-a-computers-file-systems-are-in-its-contract-staging-is-a-planned-copy.md) decisions 1, 7 and 8, [ADR 0032](../adr/0032-a-stream-reads-a-pinned-manifest-through-a-window.md) decision 6, [ADR 0026](../adr/0026-a-registry-is-a-device-a-tag-is-a-name-for-a-digest.md) decision 6, [ADR 0034](../adr/0034-a-serving-unit-loads-pinned-weights-answers-before-it-is-routed-and-is-metered-per-caller.md) decision 2, [ADR 0010](../adr/0010-platform-defaults-and-two-package-tiers.md) amendment 1, [ADR 0011](../adr/0011-device-tree-and-mount-table.md) amendment 3, and the command map rows for `ls`, `rm` and `ps`; it follows US-38 |
| Gaps already closed there | G4 (gang contract) |
| Milestones needed | M3, M4, M5, M6, M7, M8 |
| Findings in this document | L39.1 – L39.19 |

## 1. Story

**As an** ML engineer running a six-week training run, **I want** every checkpoint to be either whole and restorable or plainly not there, written without stalling 512 GPUs, kept as long as someone needs it and no longer, **so that** a failure costs the minutes since the last checkpoint and not the days since the last one that happened to be complete, and so that whatever writes it also says what it costs, where it may live and who may read it.

**Context.** After US-38 the platform runs ADRs 0001 to 0034. `--gang` requires `--checkpoint=<path>` on a zone-independent device (L5.1); a gang restarts from its checkpoint (ADR 0004 amendment 1), in another domain or smaller under `--shrink-to` (L32.4); preemption gives `checkpoint_seconds` of grace (ADR 0008) and a pool refuses intervals longer than `spot_loss_max`; a stream's position is written with each checkpoint (ADR 0032 decision 6); a resident artifact writes out what fits in a notice (ADR 0033 decision 9). Every one of these speaks of "the checkpoint" or "the last good checkpoint". None says what a checkpoint is: how its shards become one thing, when it is complete, where its copies are, how long it is kept, or how a restart knows it is good.

## 2. Actors and identities

| Role | Who | Identity Convoy sees | Notes |
|---|---|---|---|
| Runs the training | `ines` | user `ines`, group `foundation` | PyTorch with distributed checkpointing |
| Evaluates checkpoints | `wen` | user `wen`, group `evals` | reads every fifth checkpoint |
| On call for the run | `oskar` | user `oskar`, group `sre` | |
| Owns the training data's class | `amara` | user `amara`, group `security` | the corpus includes `class=restricted` licensed text, `residency=eu` |
| Manages the checkpoint bucket | Terraform | `svc:platform` | bucket, lifecycle and replication rules in the IaC repository |
| Pays | FinOps | group `finops` | |

## 3. Preconditions

- **Capabilities** (`caps`): on `h200-c` (Kubernetes, `residency=eu`): 64 nodes of 8 H200 GPUs, each node with 30 TB of local NVMe; a parallel file system `lustre-c` in the computer's `fs` (ADR 0029 decision 1), about 200 GB/s; the object store device `/dev/obj/by-id/s3-ckpt-euc1`, about 60 GB/s for this reader, replicated by a bucket rule to a second region.
- **Packages**: the training image with PyTorch distributed checkpointing; the platform toolbox.
- **Platform defaults** `explain` must print: for a process that checkpoints, the size and shard count of a checkpoint, the tiers it is written to and the time each takes, how long the GPUs stall per checkpoint and what that costs, how many checkpoints are kept and what they cost to keep, how long a restore takes and from which tier, and the class, residency and readers of the checkpoints.

## 4. Main path

```bash
# Week 1 · ines, group foundation
$ batch --gang --replicas=64 --gpu=8 --checkpoint=/mnt/ckpt/foundation-400b torchrun train.py
#  a checkpoint is a directory of 512 shard files and whatever the framework writes beside them;
#  nothing in Convoy says when the directory is a checkpoint                                       (L39.1)
#  the framework reads its checkpoint path from its own config file, /lustre/ines/ckpt, not from
#  --checkpoint; the first gang restart finds nothing under /mnt/ckpt and starts from step 0      (L39.10)
#  each checkpoint stalls the 512 GPUs for 4 minutes while it writes to the object store; 13 % of
#  the run's GPU-hours are spent waiting, and nothing shows it                                     (L39.6)

# Week 2
#  the framework writes into step_12000.tmp/ and renames it to step_12000/; on the object store a
#  rename is a copy and a delete of 5.6 TB, and a node failure halfway leaves 290 shards under
#  the new name                                                                                    (L39.3)
#  37 writes were throttled; the framework's background writer logged them at debug level and
#  printed "checkpoint saved"; three days later a restart finds 11 shards missing and falls back
#  to a checkpoint from Monday                                                                     (L39.8)
#  the object store's region is degraded for 40 minutes; the synchronous write blocks training
#  for all 40                                                                                      (L39.9)

# Week 3
$ ls /mnt/ckpt/foundation-400b
#  step_23000/ step_23500/ step_24000/ ... and 14 directories left by crashed attempts, 3 TB each  (L39.4)
#  the run restarts from `latest`, a file the program writes; one rank's shard is from step
#  23500 because its write of step 24000 failed and the old file stayed; the model loads, and
#  the loss jumps                                                                                  (L39.7)
#  a rack fails; the gang restarts with --shrink-to=56 nodes; the checkpoint was sharded for 512
#  ranks and the framework cannot load it on 448                                                  (L39.14)
#  the restore reads 5.6 TB from the object store; it takes 26 minutes, and the plan said 2       (L39.15)

# Week 4 · storage
#  the bucket holds 61 checkpoints, 340 TB; ines adds a lifecycle rule by hand to expire them
#  after 3 days; Terraform removes it on the next apply                                            (L39.2)
#  the frozen embedding and the first 20 layers' frozen weights are written again in full every
#  30 minutes                                                                                      (L39.16)
#  the bucket's replication rule copies every checkpoint to us-east-1; the corpus is
#  residency=eu, and the weights were trained on it                                               (L39.12)

# Week 5 · evals
$ batch --checkpoint-read=/mnt/ckpt/foundation-400b/step_40000 eval.py      # wen, group evals
#  evals can read every checkpoint because the bucket prefix grants the whole training account   (L39.5)
#  the training run's retention deletes step_40000 while wen's job is reading it, and again
#  after the release team chose it as the model to ship                                           (L39.11)
#  train.py launches a child eval every 5 000 steps; the child inherits --checkpoint and writes
#  its own optimizer state into the run's checkpoint directory                                   (L39.13)

# Week 6
#  oskar asks which checkpoint ADR 0004's "last good checkpoint" means, and how a restart knows it (L39.17)
#  ines asks Convoy to check that a checkpoint's tensors are right, not just its bytes             (L39.18)
#  the framework keeps a copy of each checkpoint in its peers' host memory and restores from it
#  after one node fails; Convoy sees none of it                                                   (L39.19)
```

| Step | Convoy object | Kubernetes or framework object | Where the state lives |
|---|---|---|---|
| a checkpoint | a path under `--checkpoint` | a directory of shard files and a framework metadata file | the object store, the parallel file system |
| `latest` | none | a file the program writes | beside the checkpoints |
| retention | none | a bucket lifecycle rule | the IaC repository, or the console |
| copies elsewhere | none | a bucket replication rule | a second region |
| peer copies | none | the framework's host-memory replicas | the training processes |

## 5. Abstraction coverage

| # | Aspect | Touched | How this story uses it | What to verify |
|---|---|---|---|---|
| A1 | Pipe: staged artifact, content id, cache | ● | a checkpoint's manifest of shard ids (L39.3, L39.7); unchanged shards not rewritten (L39.16) | AC-39.3, AC-39.7, AC-39.16 |
| A2 | Command: class, annotation, executable fields | ● | the checkpoint format and resharding (L39.10, L39.14) | AC-39.10, AC-39.14 |
| A3 | Session: mount table, env, cwd, attach and detach | ○ | `ls` of a checkpoint directory (L39.3) | AC-39.3 |
| A4 | Backend selection | ○ | the tier a restore reads from (L39.15) | AC-39.15 |
| A5 | Completion contract | ● | the last good checkpoint (L39.17); a failed commit is degraded (L39.8) | AC-39.8, AC-39.17 |
| A6 | Device tree | ● | the checkpoint device and its tiers (L39.9) | AC-39.9 |
| A7 | Signals and lifecycle | ● | gang restarts and shrink (L39.14); restore time (L39.15) | AC-39.14, AC-39.15 |
| A8 | Secrets as references | – | | |
| A9 | Cost | ● | GPUs stalled while writing; 340 TB kept (L39.6) | AC-39.6 |
| A10 | Identity and authorization | ● | another group reads checkpoints (L39.5) | AC-39.5 |
| A11 | Platform defaults and `caps` | ● | `checkpoint_keep`, `checkpoint_age_max`, tier rates | AC-39.2, AC-39.8 |
| A12 | Storage | ● | partial checkpoints left (L39.4); retention (L39.2) | AC-39.2, AC-39.4 |
| A13 | Networking | ○ | the store's rate for this writer (L39.9) | |
| A14 | Time and queueing | ● | the checkpoint interval and the restore time (L39.6, L39.15) | AC-39.6 |
| A15 | Audit, receipts, retention and `replay` | ● | a promoted checkpoint's lineage (L39.11); residency of copies (L39.12) | AC-39.11, AC-39.12 |
| A16 | Durability | ● | local, staged and durable copies (L39.9); peer copies (L39.19) | AC-39.9 |

## 6. Loophole probes

| # | Probe | Question for this story | Design answer | Finding |
|---|---|---|---|---|
| P1 | Imperative verb, declarative owner | a lifecycle rule added by hand to a bucket Terraform manages | ADR 0010 amendment 1: managed objects are intent | **L39.2** |
| P2 | POSIX semantics that cannot hold | a directory rename as the commit of 5.6 TB on an object store | ADR 0001: an artifact is complete or absent | **L39.3** |
| P3 | Orphaned or lost state | shards of crashed attempts left in the checkpoint directory | ADR 0029 decision 8: what a process creates it owns | **L39.4** |
| P4 | Identity leak or escalation | another group reads unreleased weights | ADR 0016 decision 2: objects belong to groups | **L39.5** |
| P5 | Invisible cost | 13 % of GPU-hours stalled on writes; 340 TB kept | ADR 0010 prices defaults; nothing prices a checkpoint | **L39.6** |
| P6 | Lying cache | `latest` points to a checkpoint with a shard from an older step | ADR 0001: content ids | **L39.7** |
| P7 | Silent failure | throttled writes logged at debug, "checkpoint saved" printed | ADR 0004 amendment 2: the degraded channel | **L39.8** |
| P8 | Partial fleet | the object store degraded for 40 minutes | ADR 0029 decision 1: a computer's own file systems | **L39.9** |
| P9 | Created elsewhere | the framework writes checkpoints where its config says | L5.1: `--checkpoint` on a zone-independent device | **L39.10** |
| P10 | Multi-party action | retention deletes a checkpoint another team is reading or shipping | ADR 0026 decision 6: what is in use is pinned | **L39.11** |
| P11 | Data at rest | checkpoints replicated outside the training data's residency | ADR 0011 amendment 3: residency on the mount | **L39.12** |
| P12 | Process-tree inheritance | a child eval writes into its parent's checkpoints | ADR 0004 amendment 3: the contract is inherited | **L39.13** |

Seven more questions without a probe: is a checkpoint an object at all (**L39.1**, open); can a checkpoint written for 512 ranks restart on 448 (**L39.14**, rule); how long does a restore take, and from where (**L39.15**, rule); must unchanged shards be written again (**L39.16**, rule); what is ADR 0004's "last good checkpoint" (**L39.17**, amend); does Convoy check the tensors inside a shard (**L39.18**, accepted); and does Convoy see copies the framework keeps in its peers' memory (**L39.19**, accepted).

## 7. Failure matrix

| Failure | Detected by | Exit | Receipt says | Recovery verb |
|---|---|---|---|---|
| a shard write fails | the commit (L39.8) | none; the checkpoint is not committed, the process is degraded past `checkpoint_age_max` | the shards missing and the age of the last commit | none; the next checkpoint |
| restart finds a shard from another step | restore verification (L39.7) | none; the previous committed checkpoint is used | the checkpoint rejected and why | none |
| restart at a different world size | plan (L39.14) | 3 where the format cannot reshard | the layout written and the layout asked | `--shrink-to` a supported size |
| durable store degraded | the tier drain (L39.9) | none; training continues on the fast tier | the checkpoint's state per tier | none |
| retention would delete a pinned checkpoint | the controller (L39.11) | none; the checkpoint is kept | the pin and its holder | none; the pin ends with the read or the release |
| a copy outside the residency | plan, or the device's caps (L39.12) | 3 | the residency and the target | remove the replication rule |
| framework writes outside `--checkpoint` | the toolbox (L39.10) | none; `explain` warns, restart from step 0 is refused | the paths written | fix the program's config |

## 8. Acceptance criteria

- **AC-39.2** Given a process that checkpoints, then how many checkpoints are kept (`--checkpoint-keep=<n>[,every=<k>]`, default `checkpoint_keep`) is part of its contract and executed by the controller; no retention is written into a device's own lifecycle rules, and `explain` warns where a device's rule would delete a checkpoint the contract keeps.
- **AC-39.3** Given a checkpoint, then it is committed by writing its manifest last (the content id, step and rank of every shard), never by a rename; `ls` lists committed checkpoints by step and shows any other as `partial` with its shard count.
- **AC-39.4** Given shards of a checkpoint that was never committed, then they belong to the attempt that wrote them and are removed when that attempt ends or the next checkpoint commits; copies on a fast tier are removed with the process.
- **AC-39.5** Given a checkpoint, then it is owned by the run's group and carries the class of the run's inputs; another group reads it only with that group's grant.
- **AC-39.6** Given a process that checkpoints, then `explain` prices each checkpoint (the GPU stall times the price of the gang, requests, bytes) and the checkpoints kept, and suggests an interval from the gang's failure rate and the write time; `ps` shows the share of time stalled on checkpoints.
- **AC-39.7** Given a restore, then every shard's content id and step are verified against the manifest before any rank loads; the checkpoint restored is the newest committed one that verifies, never a pointer the program writes.
- **AC-39.8** Given a checkpoint, then it is committed only when every shard is confirmed written and its id verified; a failed commit raises an event to the group, `ps` shows the age of the last committed checkpoint, and above `checkpoint_age_max` the process is degraded.
- **AC-39.9** Given a computer with several tiers, then a checkpoint is written to the fastest declared tier first and drained to the durable store in the background; training resumes once the first tier holds it; each checkpoint shows `local`, `staged` or `durable`, and a restart prefers the newest checkpoint whose verified copy survives.
- **AC-39.10** Given a process with `--checkpoint`, then the toolbox passes the checkpoint location to the program, the program's annotation declares its checkpoint format, writes of checkpoints elsewhere are counted and warned, and a gang restart that would start from step 0 while a checkpoint was expected is refused.
- **AC-39.11** Given a checkpoint read by another process or chosen for release, then it is pinned while read and kept while promoted; promotion makes a new artifact with lineage to the checkpoint, and retention never deletes a pinned or promoted checkpoint.
- **AC-39.12** Given a checkpoint, then every copy follows the residency and retention of its class; a device that replicates outside that residency is refused as a checkpoint device.
- **AC-39.13** Given a child of a process that checkpoints, then `--checkpoint` is not inherited; a child that reads its parent's checkpoints gets a read-only view of committed checkpoints.
- **AC-39.14** Given a restart at another world size, then the manifest's recorded layout (data, tensor and pipeline parallel sizes) is compared with the new one, and the restart is planned only where the format's annotation declares it can reshard; otherwise exit 3.
- **AC-39.15** Given a gang that restarts, then `explain` estimates the restore time from the size and the tier rates, the deadline estimate includes it, and the restore reads from the nearest tier that holds a verified copy.
- **AC-39.16** Given consecutive checkpoints, then a shard whose content id is unchanged is referenced in the new manifest, not written again, and is kept while any kept checkpoint references it.
- **AC-39.17** Given ADR 0004 amendment 1's restart, then it restores the newest committed checkpoint that verifies against its manifest, and the receipt names it and any newer checkpoint it rejected.

## 9. Persona lenses

- **ML**: wants a checkpoint to be whole or absent, written without stopping the GPUs, and restorable at a smaller size.
- **SRE**: wants the age of the last good checkpoint on the dashboard, not discovered at restart.
- **FIN**: wants 13 % of 512 GPUs waiting on writes, and 340 TB of old checkpoints, priced before they happen.
- **SEC**: wants weights trained on `residency=eu` data kept in the EU, and other groups asking before they read them.
- **PE**: wants retention in the contract, not in hand-written bucket rules Terraform reverts.
- **DS**: wants the checkpoint being evaluated not to vanish halfway through the evaluation.

## 10. Findings

| Id | Probe | Finding | Proposed disposition | Touches |
|---|---|---|---|---|
| L39.1 | none | A checkpoint has no design. ADR 0004 restarts a gang from "the last good checkpoint" and ADRs 0008, 0029, 0032 and 0033 write to it, but nothing says how 512 shards become one checkpoint, when it is complete, which copies exist on which tiers, how long it is kept, who may read it, or how a restart knows it is good. | **open** (drafted 2026-12-11 in [ADR 0035](../adr/0035-a-checkpoint-is-committed-by-its-manifest-and-restored-only-when-it-verifies.md): a checkpoint is an object of the process, listed with its state and tiers, at a location the toolbox passes and in a format the program declares; it is shards by content id and a manifest that records step, rank, layout and stream positions, with unchanged shards referenced; it is committed by its manifest written last, and partial shards belong to their attempt; it is written to the fastest tier and drained to the durable one; a restart restores the newest committed checkpoint that verifies, from the nearest verified copy, and reshards only where the format can; the age of the last commit is watched; retention is in the contract and readers pin; it belongs to the run's group and carries its data's class; `--checkpoint` is not inherited; stalls and storage are priced and an interval is suggested). The record asked for: a checkpoint as an object of the process, made of content-addressed shards and committed by a manifest written last; tiers written fast first and drained to a durable store; verified restore of the newest committed checkpoint; retention in the contract with pins for readers and promotion; layout recorded for resharding; priced stalls and storage; class and residency on every copy | ADR 0004 a1; ADR 0001 a2; ADR 0029 d1, d7; ADR 0008 |
| L39.2 | P1 | A lifecycle rule added by hand to expire checkpoints was removed by the next Terraform apply. | **rule** (applied: ADR 0035 rules; ADR 0010 rules; ADR 0013 rules): checkpoint retention is part of the process's contract (`--checkpoint-keep=<n>[,every=<k>]`, default `checkpoint_keep`) and executed by the controller; it is never written into a device's lifecycle rules, and `explain` warns where a device's rule would delete a kept checkpoint | ADR 0010 a1; ADR 0013 d4 |
| L39.3 | P2 | A rename of 5.6 TB on an object store was interrupted, leaving 290 shards under the committed name. | **rule** (applied: ADR 0035 rules; ADR 0001 rules; command map): a checkpoint is committed by writing its manifest last (content id, step and rank of every shard), never by a rename; `ls` lists committed checkpoints and shows any other as `partial` with its shard count | ADR 0001; command map `ls` |
| L39.4 | P3 | 14 directories of 3 TB from crashed attempts stayed in the checkpoint directory. | **rule** (applied: ADR 0035 rules; ADR 0029 rules; ADR 0006 rules): shards of an uncommitted checkpoint belong to the attempt that wrote them and are removed when it ends or the next checkpoint commits; fast-tier copies are removed with the process | ADR 0029 d8; ADR 0006 |
| L39.5 | P4 | `evals` read `foundation`'s unreleased checkpoints through a grant on the whole bucket prefix. | **rule** (applied: ADR 0035 rules; ADR 0016 rules; ADR 0007 rules): a checkpoint is owned by the run's group and carries the class of its inputs; another group reads it only with the owner's grant | ADR 0016 d2, d7; ADR 0007 a2 |
| L39.6 | P5 | Each checkpoint stalled 512 GPUs for 4 minutes, 13 % of the run's GPU-hours, and 340 TB of checkpoints were kept, all unpriced. | **rule** (applied: ADR 0035 rules; ADR 0010 rules; ADR 0023 rules; command map): `explain` prices each checkpoint (stall times the gang's price, requests, bytes) and the checkpoints kept, and suggests an interval from the gang's failure rate and write time; `ps` shows the share of time stalled | ADR 0010; ADR 0023 |
| L39.7 | P6 | The restart followed `latest` to a checkpoint with one shard from an older step, and the loss jumped. | **rule** (applied: ADR 0035 rules; ADR 0001 rules; ADR 0004 rules): a restore verifies every shard's content id and step against the manifest before any rank loads; it restores the newest committed checkpoint that verifies, never a pointer the program writes | ADR 0001; ADR 0004 a1 |
| L39.8 | P7 | 37 throttled writes were logged at debug level and "checkpoint saved" was printed; three days later 11 shards were missing. | **rule** (applied: ADR 0035 rules; ADR 0004 rules; ADR 0027 rules; command map): a checkpoint is committed only when every shard is confirmed written and verified; a failed commit raises an event to the group, `ps` shows the age of the last committed checkpoint, and above `checkpoint_age_max` the process is degraded | ADR 0004 a2; ADR 0027 d3 |
| L39.9 | P8 | The object store was degraded for 40 minutes and the synchronous write blocked training for all 40. | **rule** (applied: ADR 0035 rules; ADR 0029 rules; ADR 0011 rules): a checkpoint is written to the fastest tier the computer declares first and drained to the durable store in the background; training resumes once the first tier holds it; each checkpoint is `local`, `staged` or `durable`, and a restart prefers the newest whose verified copy survives | ADR 0029 d1, d7; ADR 0011 a5 |
| L39.10 | P9 | The framework wrote checkpoints where its config said, and the first gang restart started from step 0. | **rule** (applied: ADR 0035 rules; ADR 0002 rules; ADR 0004 rules): the toolbox passes the `--checkpoint` location to the program; the program's annotation declares its checkpoint format; checkpoint writes elsewhere are counted and warned; a gang restart that would start from step 0 while a checkpoint was expected is refused | ADR 0002; ADR 0004 a1; L5.1 |
| L39.11 | P10 | Retention deleted `step_40000` while `evals` read it, and again after the release team chose it. | **rule** (applied: ADR 0035 rules; ADR 0026 rules; ADR 0034 rules; ADR 0006 rules): a checkpoint read by another process is pinned while read; a checkpoint promoted for release becomes a new artifact with lineage to it and is kept; retention never deletes a pinned or promoted checkpoint | ADR 0026 d6; ADR 0034 d2; ADR 0006 a2 |
| L39.12 | P11 | A bucket replication rule copied weights trained on `residency=eu` data to us-east-1. | **rule** (applied: ADR 0035 rules; ADR 0011 rules; ADR 0007 rules; ADR 0018 rules): every copy of a checkpoint follows the residency and retention of its class; a device that replicates outside that residency is refused as a checkpoint device | ADR 0011 a3; ADR 0007 a2; ADR 0018 d8 |
| L39.13 | P12 | A child eval inherited `--checkpoint` and wrote its optimizer state into the run's checkpoints. | **rule** (applied: ADR 0035 rules; ADR 0004 rules; ADR 0013 rules): `--checkpoint` is not inherited; a child that reads its parent's checkpoints gets a read-only view of committed checkpoints | ADR 0004 a3 |
| L39.14 | none | After a rack failed, `--shrink-to=56` could not load a checkpoint sharded for 512 ranks. | **rule** (applied: ADR 0035 rules; ADR 0004 rules; ADR 0002 rules): a checkpoint's manifest records its parallel layout; a restart at another world size is planned only where the format's annotation declares it can reshard, otherwise exit 3 | ADR 0004 a1 (L32.4); ADR 0002 |
| L39.15 | none | The restore read 5.6 TB from the object store in 26 minutes, and the plan said 2. | **rule** (applied: ADR 0035 rules; ADR 0029 rules; ADR 0004 rules; command map): `explain` estimates restore time from size and tier rates, the deadline estimate includes it, and a restore reads from the nearest tier holding a verified copy | ADR 0029 d2; ADR 0004 |
| L39.16 | none | Frozen layers were written again in full every 30 minutes. | **rule** (applied: ADR 0035 rules; ADR 0001 rules): a shard whose content id is unchanged since the previous checkpoint is referenced in the new manifest, not written again, and is kept while any kept checkpoint references it | ADR 0001 |
| L39.17 | none | ADR 0004's "last good checkpoint" is defined nowhere. | **amend** (applied: ADR 0004 a1 revised) ADR 0004 amendment 1: a gang restarts from the newest committed checkpoint that verifies against its manifest; the receipt names it and any newer checkpoint it rejected | ADR 0004 a1 |
| L39.18 | none | Convoy checks a checkpoint's bytes, not its tensors. | **accepted**: Convoy verifies shards by content id and the manifest; whether the tensors are right is the framework's and the evaluation's | ADR 0002 |
| L39.19 | none | Copies a framework keeps in its peers' host memory are invisible to Convoy. | **accepted**: in-memory copies inside a process are the process's (L37.19); Convoy counts only checkpoints committed to a declared tier | ADR 0028 d9; L37.19 |
