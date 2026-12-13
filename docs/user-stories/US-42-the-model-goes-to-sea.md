# US-42 · The model goes to sea: a notebook trains it, the vessels run it, and an agent waits for them to call home

| Field | Value |
|---|---|
| Primary persona | ML |
| Secondary personas | DS, SRE, SEC, FIN, AI |
| Workload class | one model's path from a notebook to a fleet: a data scientist fine-tunes the hull-inspect model of US-35 from a notebook on a shared GPU cluster, with 8-GPU runs that checkpoint; an ML engineer promotes a checkpoint and releases it to 38 vessels that call home when they can; each vessel fine-tunes nightly on its own logs; an agent request asked to roll the model out waits weeks for the vessels; the four Draft ADRs that no later story had probed meet in one path |
| Walkthrough | written against [ADR 0030](../adr/0030-an-interactive-process-holds-a-computer-while-someone-is-attached.md) decisions 1, 3, 4, 6, 8 and 9, [ADR 0031](../adr/0031-an-edge-computer-is-reached-by-contact-and-known-by-what-it-delivers.md) decisions 1 to 4, 7 and 8, [ADR 0035](../adr/0035-a-checkpoint-is-committed-by-its-manifest-and-restored-only-when-it-verifies.md) decisions 2, 4, 6, 7, 9 and 10, [ADR 0037](../adr/0037-a-request-that-waits-is-held-by-the-controller-and-resumes-as-it-began.md) decisions 1 to 3 and 6, [ADR 0004](../adr/0004-completion-contract-and-exit-codes.md) amendments 2 and 3, [ADR 0008](../adr/0008-signal-routing.md) (`pause`), [ADR 0013](../adr/0013-native-verbs-have-one-shape.md) decision 4 (`nohup`), [ADR 0010](../adr/0010-platform-defaults-and-two-package-tiers.md) amendment 1 and [ADR 0006](../adr/0006-detach-is-not-destroy.md) amendment 3; it follows US-41 and the consistency pass, and probes the records of consistency pass M5 |
| Gaps already closed there | G4 (gang contract) |
| Milestones needed | M2, M3, M5, M6, M7, M8, M10 |
| Findings in this document | L42.1 – L42.20 |

## 1. Story

**As an** ML engineer who owns a model from the first notebook cell to the last vessel, **I want** a run started from a notebook to survive the notebook, a checkpoint to be what it says it is wherever it is, the fleet to run the version the receipts say, and a request that waits on ships to know when a ship is gone, **so that** a closed laptop costs no training, a vessel at sea loses no checkpoint, and the rollout report lena gets is true.

**Context.** After the consistency pass of 2026-12-12, thirty-three ADRs are accepted. Four stay Draft because no story after the one that asked for them has probed them (consistency pass M5): interactive processes ([ADR 0030](../adr/0030-an-interactive-process-holds-a-computer-while-someone-is-attached.md)), edge computers reached by contact ([ADR 0031](../adr/0031-an-edge-computer-is-reached-by-contact-and-known-by-what-it-delivers.md)), checkpoints ([ADR 0035](../adr/0035-a-checkpoint-is-committed-by-its-manifest-and-restored-only-when-it-verifies.md)) and requests that wait ([ADR 0037](../adr/0037-a-request-that-waits-is-held-by-the-controller-and-resumes-as-it-began.md)). Each was written from one story and read against the others only in the consistency pass. This story takes one model through all four: a notebook launches a checkpointing run, a checkpoint is promoted and released to the vessels of US-35, the vessels checkpoint their own fine-tuning while out of contact, and an agent request waits on the fleet.

## 2. Actors and identities

| Role | Who | Identity Convoy sees | Notes |
|---|---|---|---|
| Fine-tunes in a notebook | `ines` | user `ines`, group `vision` | notebook pid 9120 on `h100-a` |
| Attached to her notebook | `tomas` | user `tomas`, group `vision` | grant `write` |
| Promotes and releases | `kofi` | user `kofi`, group `vision` | owns `hull-inspect` |
| Owns the fleet manager's repository | `marine-ops` | group `marine-ops` | the fleet manager is the vessels' operator (ADR 0031 decision 1) |
| Crews | none | none; actions on board reach Convoy as device reports | a master's panel, the fleet manager's console |
| Asks for the rollout | `lena` | user `lena`, group `marine-ops` | through the app `opsdesk` |
| Owns the agent | `noor` | user `noor`, group `fleet-ai` | unit `fleet-agent` |
| Owns the data's class | `amara` | user `amara`, group `security` | vessel logs that name crew shifts are `class=restricted`, `residency=eu` |
| Pays | FinOps | group `finops` | |

## 3. Preconditions

- **Capabilities** (`caps`): on `h100-a`: an `interactive` shape with a notebook hub, `interactive_max` 12 h, `detach_grace` 30 min; checkpoint tiers `nvme-local` and `lustre`, the durable store `/dev/obj/by-topology/eu-central-1/cas`; 38 edge computers `/dev/compute/by-id/edge-fm-v01` to `-v38` under `by-label/fleet=vessels`, `contact_max` 21 d, links `port`, `leo` and `lband`.
- **Packages**: the fleet manager's driver (ADR 0031 decision 1); `hull-inspect` annotated `checkpoint: torch-dcp`; `jupyter` annotated `interactive`, with no `checkpoint:`; `fleet-agent` with `waits: child: 30d`.
- **Platform defaults** `explain` must print: for a process launched from inside an interactive one, which deadline it runs under and who its actor is; for a checkpoint, which tier holds which copy and when the durable copy is expected; for a release to computers reached by contact, what each device is sent and what it runs; for a request waiting on them, how long its delegation lasts and what it will hear before its child ends.

## 4. Main path

```bash
# Monday 09:00 · ines, group vision, opens a notebook on h100-a to fine-tune hull-inspect
$ run -it --app=jupyter --gpu=whole --keep
$ attach 9120 --grant=tomas:write
# 10:30 · a cell launches the fine-tune, torchrun on 8 GPUs with --checkpoint=/ckpt/hull-inspect-v2
#  the run inherits the notebook's deadline; interactive_max ends the notebook at 21:00 and the
#  run with it, at step 11 400 of 18 000, though a launch from inside is to outlive the notebook   (L42.1)
#  tomas ran the cell that launched a second sweep; its receipt names ines as the actor            (L42.2)
# 14:00 · tomas, in a terminal of his own (run -it --gpu=8), types nohup torchrun … & and closes
#  his laptop; detach_grace releases the terminal's process, and the run ends with it              (L42.3)
#  the end was warned, but nothing took a checkpoint; the last commit was three hours earlier      (L42.4)

# Tuesday · ines evaluates in the notebook with --checkpoint-read=latest, then runs the same
#  evaluation as a batch stage; the stage is a cache hit on Monday's result, five checkpoints later (L42.5)
#  the notebook, kept for nine days, pinned every checkpoint `latest` moved to: 7.2 TB past
#  --checkpoint-keep, priced on no line                                                            (L42.6)

# Wednesday · kofi promotes step 18 000 for release as /models/hull-inspect/v2
#  the training script existed only as a cell in ines's notebook; the promotion took it anyway     (L42.7)

# Thursday · kofi sends v2 to the fleet of 38 vessels
$ release hull-inspect --model=/models/hull-inspect/v2 --on=/dev/compute/by-label/fleet=vessels
#  marine-ops's own repository declares the hull-inspect component in the fleet manager's
#  deployment; each of its syncs puts v1 back, and Convoy writes v2 again                          (L42.8)
#  every vessel receives all 14 GB of weights over its satellite link, though two shards changed   (L42.9)
#  vessel 12's crew had installed v1.5 from the fleet manager's console; the receipts say v2       (L42.10)
#  the training logs are residency=eu; vessel 31, registered in eu, takes v2 in Singapore          (L42.11)
$ run -it --on=/dev/compute/by-id/edge-fm-v04       # vessel 4 is in port at Rotterdam
#  ADR 0030 gives an edge computer no interactive shape; the shell sits in pending-contact         (L42.12)

# The following weeks · each vessel fine-tunes nightly on its own logs with --checkpoint
#  out of contact for three weeks, every run is degraded by checkpoint_age_max on the durable
#  tier, and each run's end removes its local checkpoints, which were the only copies              (L42.13)
#  vessel 20 is sold; rm of its computer leaves restricted checkpoints on its disk past their
#  class's retention, because they were the only copies                                            (L42.14)

# Monday, week 2 · lena asks fleet-agent, through opsdesk, to roll v2 out and report
#  the request starts the fan-out with batch and waits on it; the agent declares waits: child: 30d
#  delegation_max is 7 days; on day 19 the request resumes, and every step that needs lena's
#  rights ends with exit 3                                                                         (L42.15)
#  vessel 27 went lost on day 12; the request heard nothing until its child ended on day 30        (L42.16)
#  a laptop on a vessel posted an event to the request's status path with the wait's id, and
#  the request recorded four deliveries that had not happened                                      (L42.17)
#  the fan-out ended at its floor with 34 of 38; the other four pulled v2 weeks later, after
#  the process and its receipt had closed, and nothing recorded it                                 (L42.18)
#  the request's wait deadline passed with its children still running on two vessels; they ran
#  nine more days, and their cost reached no receipt                                               (L42.19)
#  noor asks for the on-board assistant, a unit on each vessel, to suspend its requests while
#  the vessel is out of contact                                                                    (L42.20)
```

| Step | Convoy object | Kubernetes or fleet object | Where the state lives |
|---|---|---|---|
| a run launched from a notebook cell | a child of the interactive process, under its deadline | a PyTorchJob | the notebook's contract |
| `nohup` in a notebook's terminal | nothing; a background job of the terminal | a process in the notebook's pod | the pod |
| a read of `latest` | a pin on every step it read | none | the checkpoint device |
| v2 on the fleet | a release to a fleet view | the fleet manager's deployment, also declared in marine-ops's repository | two writers |
| a vessel's nightly checkpoints | checkpoints on the device's local tier | files on the vessel's disk | the only copy |
| the rollout | a suspended request waiting on a child on 38 edge computers | none | the controller's journal |

## 5. Abstraction coverage

| # | Aspect | Touched | How this story uses it | What to verify |
|---|---|---|---|---|
| A1 | Pipe: staged artifact, content id, cache | ● | `latest` in an artifact id (L42.5); weights sent by shard (L42.9) | AC-42.5, AC-42.9 |
| A2 | Command: class, annotation, executable fields | ● | `checkpoint:` on a program in an interactive terminal (L42.4) | AC-42.4 |
| A3 | Session: mount table, env, cwd, attach and detach | ● | who launches from a shared notebook (L42.2); `nohup` inside it (L42.3) | AC-42.2, AC-42.3 |
| A4 | Backend selection | ○ | an interactive request to an edge computer (L42.12) | AC-42.12 |
| A5 | Completion contract | ● | a launch's deadline (L42.1); a fan-out's end (L42.18) | AC-42.1, AC-42.18 |
| A6 | Device tree | ○ | a fleet view as a release target (L42.8) | AC-42.8 |
| A7 | Signals and lifecycle | ● | a warned end and a final checkpoint (L42.4); cancels queued until contact (L42.19) | AC-42.4, AC-42.19 |
| A8 | Secrets as references | ○ | a delegation held for weeks (L42.15) | AC-42.15 |
| A9 | Cost | ● | pins held by a notebook (L42.6); weights resent over satellite (L42.9); spend after a request ended (L42.19) | AC-42.6, AC-42.9, AC-42.19 |
| A10 | Identity and authorization | ● | a guest's launch (L42.2); a forged event (L42.17); a delegation shorter than the wait (L42.15) | AC-42.2, AC-42.15, AC-42.17 |
| A11 | Platform defaults and `caps` | ● | `interactive_max`, `detach_grace`, `checkpoint_age_max`, `contact_max`, `delegation_max` | AC-42.1, AC-42.13, AC-42.15 |
| A12 | Storage | ● | checkpoints that are the only copy (L42.13, L42.14) | AC-42.13, AC-42.14 |
| A13 | Networking | ● | link classes for weights (L42.9); events on a status path (L42.17) | AC-42.9, AC-42.17 |
| A14 | Time and queueing | ● | contacts weeks apart (L42.13, L42.16) | AC-42.13, AC-42.16 |
| A15 | Audit, receipts, retention and `replay` | ● | a receipt naming the wrong actor (L42.2) or the wrong version (L42.10) | AC-42.2, AC-42.10 |
| A16 | Durability | ● | a closed laptop (L42.3, L42.4); local checkpoints at sea (L42.13) | AC-42.3, AC-42.4, AC-42.13 |

## 6. Loophole probes

| # | Probe | Question for this story | Design answer | Finding |
|---|---|---|---|---|
| P1 | Imperative verb, declarative owner | a fleet manager component both Convoy and marine-ops's repository declare | ADR 0031 decision 3: merged with others' components, never replacing them | **L42.8** |
| P2 | POSIX semantics that cannot hold | `nohup … &` typed in a notebook's terminal, then the laptop closed | ADR 0030 decision 4: released after `detach_grace`; ADR 0013 decision 4: `nohup` promotes | **L42.3** |
| P3 | Orphaned or lost state | local checkpoints removed at a run's end on a vessel out of contact | ADR 0035 decision 4: copies on the computer go with the process | **L42.13** |
| P4 | Identity leak or escalation | an event posted with a wait's id from a laptop on board | ADR 0037 decision 2: the first matching event resumes | **L42.17** |
| P5 | Invisible cost | a notebook pinning every checkpoint `latest` moved to | ADR 0035 decision 9: a reader pins while it reads | **L42.6** |
| P6 | Lying cache | a cache hit on `latest` five checkpoints later | ADR 0001 amendment 1: the artifact id covers the inputs | **L42.5** |
| P7 | Silent failure | a vessel turned `lost` under a waiting request | ADR 0031 decision 3: `lost` after `contact_max`; ADR 0037 decision 2: resume on the outcome | **L42.16** |
| P8 | Partial fleet | a fan-out ended at its floor with four vessels still to call | ADR 0031 decision 3; ADR 0004 amendment 2 | **L42.18** |
| P9 | Created elsewhere | a model the crew installed from the fleet manager's console | ADR 0031 decision 8: `outside Convoy` | **L42.10** |
| P10 | Multi-party action | a guest's cell launching under the owner's name | ADR 0030 decision 9: the person attached | **L42.2** |
| P11 | Data at rest | restricted checkpoints left on a sold vessel | ADR 0031 decision 7: never wipes an only copy | **L42.14** |
| P12 | Process-tree inheritance | a run from a notebook cell ended by the notebook's `interactive_max` | ADR 0030 decision 9; ADR 0004 amendment 3 | **L42.1** |

Eight more questions without a probe: does a warned end take a checkpoint (**L42.4**, rule); can a promotion carry a notebook's code (**L42.7**, rule); are weights sent whole (**L42.9**, rule); is a vessel's residency its flag or its port (**L42.11**, rule); can a terminal open on an edge computer (**L42.12**, amend); can a wait outlast its delegation (**L42.15**, rule); who pays for children that outlive their request at sea (**L42.19**, rule); and can a unit on a vessel suspend its requests (**L42.20**, accepted).

## 7. Failure matrix

| Failure | Detected by | Exit | Receipt says | Recovery verb |
|---|---|---|---|---|
| a notebook reaches `interactive_max` with a run it launched | the controller (L42.1) | none for the run, which keeps its own deadline | the run, its launcher and both deadlines | none |
| a warned end of an interactive process with a `checkpoint:` program | the controller (L42.4) | 2, after the final checkpoint commits | the final checkpoint and its tier | `run` from the checkpoint |
| a component another source declares | `release` (L42.8) | 3 | the other source | the change as intent in that source |
| a component replaced on a device outside Convoy | the driver at contact (L42.10) | none; the device shows `drifted` | what runs, and since which contact | `release` again |
| a delivery to a device outside its class's location | the driver (L42.11) | none; `held: location` | the device's reported location | none |
| a wait longer than the request's delegation | the wait (L42.15) | 3 when made | both durations | the user renews the delegation |
| a vessel turns `silent` or `lost` under a waiting request | the controller (L42.16) | none; `request.waiting` raised | the device and its last contact | the agent's own handling |
| an event from a sender the wait does not name | the controller (L42.17) | refused | the sender and the wait | none |

## 8. Acceptance criteria

- **AC-42.1** Given a process launched from inside an interactive process, then it inherits that process's budget, actor, class and residency but not the deadline that `interactive_max`, `detach_grace` and `interactive_idle` set; its deadline comes from its own flags or the platform default, and it runs on when the interactive process ends.
- **AC-42.2** Given an interactive process with several people attached, then a launch from inside has as its actor the person whose input ran it, as the attach channel or the application reports; where the application cannot say, only the owner may launch, and a guest launches only under a grant that says `launch`.
- **AC-42.3** Given `nohup <command>` typed in an interactive process's terminal, then it is a launch from inside (AC-42.1) and outlives the terminal as an ordinary process; `disown` and `setsid` there are warned that the job ends with the interactive process.
- **AC-42.4** Given a warned end of an interactive process whose foreground or background program declares `checkpoint:`, then before the computer is released the program is asked for a final checkpoint, as `pause` asks (ADR 0008), written to the fastest tier that survives the end, and the warning says so; with `checkpoint: none`, the warning says nothing will be saved.
- **AC-42.5** Given `--checkpoint-read=latest`, then `latest` resolves at plan time to a step and its manifest's content id, which are part of the reader's artifact id and printed by `explain` and the receipt.
- **AC-42.6** Given a reader of `latest` that stays open, then it pins one checkpoint at a time, releasing the previous pin when `latest` moves; pins held by an interactive process are listed in `ps` and priced on its line.
- **AC-42.7** Given a process launched from inside an interactive process, then the files it runs are recorded by content id; if any came from the home device rather than an image or a pinned path, its outputs, checkpoints included, carry the lineage `interactive`, and promotion for release is refused with exit 3 until a batch stage reproduces them or the files are released.
- **AC-42.8** Given a fleet manager deployment, then each component in it has one writer; Convoy refuses with exit 3 to write a component another source declares, naming the source, and offers the change as intent there.
- **AC-42.9** Given an artifact sent to an edge computer, then only the shards whose content ids the device does not hold are sent, as images move by changed layers, and `explain` prices the delta per link class.
- **AC-42.10** Given a contact, then the driver compares each Convoy component with what the device reports running; a component replaced outside Convoy is shown as `drifted` with what runs instead, receipts of work on the device name what it ran, and Convoy does not overwrite the drift until a new release asks.
- **AC-42.11** Given an edge computer, then its residency is the one its contract declares, never its position; a delivery checks the artifact's residency against it and, where the class's handling requires a location inside the residency, the device's last reported location, holding the delivery as `held: location` until the device reports a location inside.
- **AC-42.12** Given `run -it` on an edge computer, then it is refused with exit 3 at plan time, because the edge kind's interactive shape is `none`; a terminal on a device is the fleet manager's or the crew's, and is shown as `outside Convoy`.
- **AC-42.13** Given a checkpoint on an edge computer, then its local copy is `only copy on <device>` and kept, whatever the process's end, until a slower tier commits it at a contact; `checkpoint_age_max` is measured on the fastest tier, and the durable tier's age is shown against the expected next contact and degrades the process only past `contact_grace`.
- **AC-42.14** Given `rm` of an edge computer that holds only copies, then they are drained at its next contacts first, and the device is shown `retiring` until then; data past its class's retention is wiped at contact even where it is the only copy, data under a hold is never wiped, and the receipt lists both.
- **AC-42.15** Given a request with a user, then a wait whose deadline passes `delegation_max` is refused when made with exit 3, naming both; the user may renew the delegation through the request's status path before it ends, under their current rights.
- **AC-42.16** Given a request waiting on a child on edge computers, then a device turning `silent` or `lost` raises `request.waiting` to the agent's group with the device and its last contact, without resuming the request; `ps` shows each device's state under the request, and the request resumes when the child ends.
- **AC-42.17** Given a wait on an outside event, then the wait names its sender (a device identity, a group or the calling app); only an event authenticated as that sender resumes the request, and others are recorded and refused.
- **AC-42.18** Given a fan-out to edge computers that ends, then the desired state for devices it did not reach is withdrawn at their next contact, the receipt lists those devices, and a later release names them again.
- **AC-42.19** Given a request that ends with children on edge computers out of contact, then their cancels are `queued until contact`, the request's receipt stays open until each cancel is delivered or the device is `lost`, and their spend lands on the request's receipt.

## 9. Persona lenses

- **ML**: wants a run launched from a notebook to finish, and a promoted checkpoint to be reproducible.
- **DS**: wants to close her laptop without losing a run, and to evaluate the checkpoint she thinks she is evaluating.
- **SRE**: wants the receipts to say which version each vessel runs, and a lost vessel to be news the day it is lost.
- **SEC**: wants restricted checkpoints off a sold ship, no guest launching as the owner, and no event resuming a request because someone knew its id.
- **FIN**: wants pins priced, weights sent as deltas over satellite, and spend after a request's end on its receipt.
- **AI**: wants a request to wait as long as the fleet needs without outliving the rights it acts under.

## 10. Findings

| Id | Probe | Finding | Proposed disposition | Touches |
|---|---|---|---|---|
| L42.1 | P12 | A run launched from a notebook cell inherited the notebook's deadline under ADR 0004 amendment 3 and was ended at `interactive_max`, though ADR 0030 decision 9 says it outlives the notebook. | **amend** (applied: ADR 0030 d9 revised) ADR 0030 decision 9: a launch from inside inherits the interactive process's budget, actor, class and residency, but not the deadline that `interactive_max`, `detach_grace` and `interactive_idle` set, which bind only the interactive process; its deadline is its own flags' or the platform default | ADR 0030 d9; ADR 0004 a3 |
| L42.2 | P10 | `tomas`, attached with `write`, ran the cell that launched a sweep; the receipt named `ines`. | **rule** (applied: ADR 0030 rules; ADR 0016 rules; command map): a launch from inside an interactive process has as its actor the attached person whose input ran it, as the attach channel or the application reports; where the application cannot say, only the owner may launch; a guest launches only under a grant that says `launch` | ADR 0030 d3, d9; ADR 0016 d4 |
| L42.3 | P2 | `nohup torchrun … &` in a notebook's terminal kept the run in the notebook's pod, and `detach_grace` ended both. | **rule** (applied: ADR 0030 rules; ADR 0013 rules; command map): `nohup <command>` in an interactive process's terminal is a launch from inside (ADR 0030 decision 9) and outlives it as an ordinary process; `disown` and `setsid` there are warned that the job ends with the interactive process | ADR 0030 d4, d9; ADR 0013 d4 |
| L42.4 | none | A warned end released eight GPUs with no checkpoint; the last commit was three hours old. | **rule** (applied: ADR 0030 rules; ADR 0035 rules; ADR 0008 rules): at a warned end of an interactive process running a program that declares `checkpoint:`, the program is asked for a final checkpoint as `pause` asks (ADR 0008), written to the fastest tier that survives, before the computer is released; the warning says so, and with `checkpoint: none` it says nothing will be saved | ADR 0030 d6; ADR 0035 d10; ADR 0008 |
| L42.5 | P6 | A batch evaluation of `latest` was a cache hit on Monday's result five checkpoints later. | **rule** (applied: ADR 0035 rules; ADR 0001 rules; command map): `--checkpoint-read=latest` resolves at plan time to a step and its manifest's content id, which are part of the reader's artifact id and printed by `explain` and the receipt | ADR 0035 d9; ADR 0001 a1 |
| L42.6 | P5 | A notebook kept nine days pinned every checkpoint `latest` reached, 7.2 TB past retention, priced nowhere. | **rule** (applied: ADR 0035 rules; ADR 0030 rules; command map): a reader of `latest` pins one checkpoint at a time and releases the previous pin when `latest` moves; pins held by an interactive process are listed in `ps` and priced on its line | ADR 0035 d7, d9; ADR 0030 d5 |
| L42.7 | none | A checkpoint from a run whose script existed only in a notebook cell was promoted for release. | **rule** (applied: ADR 0030 rules; ADR 0035 rules; ADR 0034 rules): a process launched from inside an interactive process records the files it runs by content id; if any came from the home device rather than an image or a pinned path, its outputs, checkpoints included, carry the lineage `interactive` (ADR 0030 decision 8), and promotion for release is refused with exit 3 until a batch stage reproduces them or the files are released | ADR 0030 d8; ADR 0035 d7; ADR 0034 d2 |
| L42.8 | P1 | Convoy and marine-ops's repository both declared the hull-inspect component; each sync undid the other. | **rule** (applied: ADR 0031 rules; ADR 0010 rules; command map): each component of a fleet manager deployment has one writer; Convoy refuses with exit 3 to write a component another source declares, naming the source, and offers the change as intent there (S4) | ADR 0031 d3 (L35.11); ADR 0010 a1 |
| L42.9 | none | Every vessel received all 14 GB of weights though two shards changed; L35.6 sends only changed layers of images. | **rule** (applied: ADR 0031 rules; ADR 0001 rules; command map): an artifact sent to an edge computer moves only the shards whose content ids the device does not hold; `explain` prices the delta per link class | ADR 0031 d5; ADR 0035 d2; ADR 0001 |
| L42.10 | P9 | Vessel 12 ran a model the crew installed; the receipts said v2. | **rule** (applied: ADR 0031 rules; ADR 0009 rules; command map): at each contact the driver compares Convoy's components with what the device reports running; a replaced component is `drifted`, with what runs instead; receipts of work on the device name what it ran; Convoy does not overwrite drift until a new release asks (S9) | ADR 0031 d8; ADR 0009 |
| L42.11 | none | Weights trained on `residency=eu` logs went to an eu vessel lying in Singapore. | **rule** (applied: ADR 0031 rules; ADR 0006 rules; ADR 0011 rules; command map): an edge computer's residency is the one its contract declares, never its position; a delivery checks the artifact's residency against it and, where the class's handling requires a location inside the residency, the device's last reported location, holding the delivery as `held: location` until it is inside | ADR 0031 d4; ADR 0006 a3; ADR 0011 a3 |
| L42.12 | none | `run -it` on a vessel in port sat in `pending-contact`; ADR 0030 decision 1 lists no interactive shape for `edge`. | **amend** (applied: ADR 0030 d1 revised) ADR 0030 decision 1: the `edge` kind's interactive shape is `none`, and `explain` refuses with exit 3; a terminal on a device is the fleet manager's or the crew's, shown as `outside Convoy` (ADR 0031 decision 8) | ADR 0030 d1; ADR 0031 d1, d8 |
| L42.13 | P3 | Out of contact, every nightly run on a vessel was degraded, and each run's end removed its local checkpoints, the only copies. | **rule** (applied: ADR 0035 rules; ADR 0031 rules): on an edge computer a checkpoint's local copy is `only copy on <device>` and kept, whatever the process's end, until a slower tier commits it at a contact; `checkpoint_age_max` is measured on the fastest tier, and the durable tier's age is shown against the expected next contact, degrading the process only past `contact_grace` (S11) | ADR 0035 d4, d6; ADR 0031 d2, d4 |
| L42.14 | P11 | A sold vessel kept restricted checkpoints past their class's retention because they were the only copies. | **rule** (applied: ADR 0031 rules; ADR 0006 rules; ADR 0035 rules; command map): `rm` of an edge computer drains its only copies at its next contacts first, showing the device `retiring`; data past its class's retention is wiped at contact even where it is the only copy, data under a hold is never wiped, and the receipt lists both (S6) | ADR 0031 d7; ADR 0006 a3; ADR 0035 d8 |
| L42.15 | none | A 30-day wait outlived a 7-day delegation, and the request resumed into exit 3 on day 19. | **rule** (applied: ADR 0037 rules; ADR 0016 rules; command map): a wait whose deadline passes `delegation_max` on a request with a user is refused when made, with exit 3 naming both; the user may renew the delegation through the request's status path before it ends, under their current rights (S15) | ADR 0037 d3, d6; ADR 0016 d4 |
| L42.16 | P7 | A vessel went `lost` on day 12; the request heard nothing until day 30. | **rule** (applied: ADR 0037 rules; ADR 0031 rules; ADR 0027 rules; command map): a device turning `silent` or `lost` under a child a request waits on raises `request.waiting` to the agent's group with the device and its last contact, without resuming the request; `ps` shows each device's state under the request (S11) | ADR 0037 d2; ADR 0031 d3; ADR 0027 d3 |
| L42.17 | P4 | A laptop on board posted an event with the wait's id, and the request recorded four deliveries that had not happened. | **rule** (applied: ADR 0037 rules; ADR 0031 rules; ADR 0019 rules): a wait on an outside event names its sender (a device identity, a group or the calling app); only an event authenticated as that sender resumes the request, and others are recorded and refused | ADR 0037 d2; ADR 0031 d7; ADR 0019 d9 |
| L42.18 | P8 | Four vessels the fan-out never reached pulled v2 weeks after it ended, and nothing recorded it. | **rule** (applied: ADR 0031 rules; ADR 0004 rules; command map): when a fan-out to edge computers ends, the desired state for devices it did not reach is withdrawn at their next contact; the receipt lists them, and a later release names them again | ADR 0031 d3; ADR 0004 a2 |
| L42.19 | none | Children on two vessels ran nine days past their request's end, and their cost reached no receipt. | **rule** (applied: ADR 0037 rules; ADR 0031 rules; command map): when a request ends with children on edge computers out of contact, their cancels are `queued until contact`; the request's receipt stays open until each cancel is delivered or the device is `lost`, and their spend lands on it (S11) | ADR 0037 d3; ADR 0031 d6 |
| L42.20 | none | A unit on a vessel cannot suspend its requests while out of contact: the controller's journal is ashore. | **accepted** (recorded: ADR 0037 d10): requests of a unit on an edge computer do not suspend; its `waits:` annotation is refused there with exit 3, and long waits are made by a unit ashore | ADR 0037 d1; ADR 0031 d1 |
