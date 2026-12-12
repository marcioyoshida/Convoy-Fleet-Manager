# Consistency pass · 2026-12-12

All 37 ADRs are Proposed or Draft. Before any is accepted, they should agree with each other. This pass reads them together, after US-41 was applied and with every finding in the register settled, and lists where they do not agree. Each entry names the text that should change. The 37 entries marked **fix, applied** were applied on 2026-12-12, each marked inline `(revised 2026-12-12, consistency pass <id>)` or by a dated Note; the 3 marked **decided** were settled by the owner on 2026-12-12 and applied; the 20 still marked **decide** need the owner's choice first.

## Method

- **Mechanical checks** over `docs/`, `README.md` and `ROADMAP.md`: every `ADR NNNN decision N` and `amendment N` reference resolves (all do); every `rule` and `amend` finding in the register is written into an ADR, the command map, the compiler or the roadmap (all 419 are); flags used in ADRs against ADR 0013 decision 11; platform defaults against a single list; open items in each ADR's Consequences against later ADRs and stories.
- **Four readings by theme**, each of a set of ADRs in full, Rules sections, amendments and notes included: the contract and lifecycle (0003, 0004, 0006, 0008, 0013, 0017, 0020, 0030, 0033 to 0037); identity, rights and approvals (0005, 0007, 0016 to 0020, 0027, 0031, 0036, 0037); data and storage (0001, 0006, 0009, 0011, 0012, 0015, 0022, 0026, 0028, 0029, 0032, 0033, 0035); compute, placement and cost (0002, 0003, 0010, 0014, 0021, 0023, 0024, 0025, 0030, 0031, 0034). Every quote behind a finding was checked against the file; the key ones were checked again before this was written.

A finding is one of: **contradiction** (two texts cannot both hold), **unmarked supersession** (a later text changes an earlier one that carries no revision mark or Note), **naming drift** (one thing with two names, or one name for two things), **stale** (a reference or open item that is no longer true).

## Summary

| Type | Count |
|---|---|
| contradiction | 27 |
| unmarked supersession | 10 |
| naming drift | 18 |
| stale | 5 |
| **total** | **60** |

Six themes account for most of them, and each is one decision rather than many edits:

1. **Exit codes for running out.** A deadline or a bounded wait that runs out is exit 2 in ADR 0004, but exit 3 in four places, and a refusal is exit 2 in one (A2, A3, A4, A12, A13, D7). Decided 2026-12-12: running out of time or budget is 2; a refusal, a denial or an approval not given before its own timeout is 3; anything else maps to one of the five codes, never a raw status (A2, A3 and A4 decided this way and applied; A12, A13 and D7 were fixes).
2. **Two ids called "content id".** ADR 0001's id hashes the recipe; ADRs 0029, 0033 and 0035 verify and deduplicate by a hash of the bytes; large objects have two definitions (C1, C11).
3. **Data class.** `class=restricted` is used by seven ADRs and defined by none; ADR 0007 amendment 2 defines retention classes only (C6, C13).
4. **Who launched work runs as.** ADR 0016 says launched work never carries a user's credential and resumes as the group's service identity; ADRs 0036 and 0037 give requests a delegated user credential, and ADR 0017 still resumes every gate as the service identity (B1, B2, B3, B10, B11).
5. **Where an approval may be answered.** Sessions only (ADR 0016, ADR 0017's Declined table), channels with `act=approve` (ADR 0027, ADR 0017 decision 5), and app screens (ADR 0037) (B4, B5, B8).
6. **Flags and defaults outside their records.** ADR 0013 decision 11 says flags not in it do not exist, and 59 flags used in other ADRs are not in it; 16 platform defaults are named only in the ADR that introduced them (M1, M2, D1, A11).

ADRs 0005, 0009, 0015 and 0022 have no finding of their own; they depend only on M1. Four ADRs have never been probed by a later story: 0030, 0031, 0035 and 0037 (M5).

## Mechanical

| Id | Type | Finding | Resolution | Kind |
|---|---|---|---|---|
| M1 | contradiction | ADR 0013 decision 11: "Flags not in this record do not exist." 59 flags used in other ADRs are not in ADR 0013, among them `--hold` (0006, 0012, 0023), `--shrink-to` (0004, 0028, 0035), `--spot` (0030), `--pty` (0025, 0030), `--residency` (0016, 0020, 0024), `--yes` (0005, 0017, 0019, 0020); most are on device and platform verbs, which decisions 8 and 9 list without a flag table. | Narrow decision 11 to the contract, `wait` and unit verbs of decisions 4, 5 and 7, let device and platform verbs keep their flags in the ADR that defines them, and add a flag index to the command map | decide |
| M2 | naming drift | Platform defaults have no single list. ADR 0010 holds them as scattered rule pointers; 16 are named only in their own ADR: `collector_stale_max`, `exclusion_max`, `node_health_budget`, `node_health_policy` (0021); `completion_device`, `gloss_top_k` (0014, 0013); `contact_max` (0031); `fifo_device` (0012); `lend_max`, `lend_file_max`, `worktree_retention` (0022); `local_max` (0020); `spot_loss_max` (0008); `telemetry_query_max`, `unknown_max` (0023); `transfer_min` (0029). | A defaults table in ADR 0010 (name, unit, what it bounds, defining ADR), which `explain` reads from | fix, applied |
| M3 | stale | Open items in Consequences that later work settled: 0019 (long-lived connections across a release, rule L20.10); 0025 (file systems, ADR 0029; interactive work on a scheduler, ADR 0030; edge computers, ADR 0031; a probing story, US-30 onward); 0026, 0027, 0028, 0033 (a probing story: US-31, US-34, US-34, US-38); 0029 (scheduler interactive, ADR 0030; inputs too large to stage, ADR 0032; story, US-34); 0032 (outputs too large to stage, ADR 0035; story, US-39); 0034 (agents calling several units, ADR 0036; story, US-39); 0036 (requests that wait, ADR 0037; story, US-41). | Strike each settled item with a pointer to where it was settled | fix, applied |
| M4 | naming drift | Status vocabulary: ADRs 0001 to 0010 are `Proposed`, 0011 to 0037 `Draft`; both mean not accepted, and 0001 to 0010 state their decisions as prose rather than numbered items, which the later ADRs cite as `decision N` only from 0011 on. | One ladder (`Draft`, `Accepted`, `Superseded`) for all; number the decisions of 0001 to 0010 when each is accepted | decide |
| M5 | stale | ADRs never probed by a later story: 0030, 0031, 0035, 0037. Each lists "a story that probes this record" as open. | Probe them before accepting them; they are the next story candidates | decide |
| M6 | stale | ADRs 0033 and 0034 label "ADR 0024 decision 8" as "framework runtimes inside a process"; decision 8 is "A device not installed by a module is still a device, and says so", which L32.11 and L37.10 rightly cite for a store inside a process. The label is wrong, and ADR 0034 decision 1 and the register row for L38.18 (inference-server internals) cite decision 8 where L32.11 and L37.19 are meant. Refined when applied: the first reading called every citation wrong. | Correct the label in ADRs 0033 and 0034, and the L38.18 citations in ADR 0034, the register and US-38 | fix, applied |

## Contract and lifecycle

| Id | Type | Finding | Resolution | Kind |
|---|---|---|---|---|
| A1 | contradiction | `wait` subjects: ADR 0013 decision 5 now says "four subjects" counting a request (L41.17), but ADR 0017 decision 8 already added `wait --approval <pid>` as the fourth, which decision 5's synopsis never listed; ADR 0004's note still says "the three subjects of `wait`". There are five. | List all five in decision 5 with `--approval` and its codes; correct ADR 0013's Consequences, ADR 0004's note, and L41.17's wording | fix, applied |
| A2 | contradiction | ADR 0004 amendment 1 (L32.4) and ADR 0028 decision 4: a gang that cannot restart in its domain "ends with exit 3" at its deadline; ADR 0004's codes make a deadline 2. | Exit 2, under theme 1 | decided 2026-12-12: exit 2; a gang no domain could ever hold is refused at plan time with 3, applied |
| A3 | contradiction | ADR 0017 decision 7: an approval timeout exits 3, and decision 2 defaults the timeout to the remaining deadline, so the same moment is 3 by one rule and 2 by ADR 0004. | Say which wins: 2 when the deadline bound it, 3 when the policy's own timeout did | decided 2026-12-12: split by cause; 2 when the deadline ended the wait, 3 when the policy's own timeout or a deny did, applied |
| A4 | contradiction | ADR 0036 decision 3: a request over budget ends with the fallback answer, degraded (0); ADR 0004: budget exceeded is 2. | Choose under theme 1, and mark ADR 0004 or ADR 0036 | decided 2026-12-12: exit 2; the fallback answer is the declared action at budget, and a routing fallback still only degrades, applied |
| A5 | unmarked supersession | ADR 0037 decision 3 replaces a suspended request's deadline with its wait deadline, which may exceed the parent's remaining time that ADR 0004 amendment 3 caps it by; amendment 3 carries no mark for L41.13. | Revise amendment 3 inline for L41.13, saying whether a process caller's cap still binds after suspension | decide |
| A6 | unmarked supersession | ADR 0008 amendment 4 and rule L16.3: a group stop-with-checkpoint counts one retry; ADR 0004 rule L23.11: a restart caused by a node health action is an infrastructure retry, separate from `--retries`. | Revise ADR 0008 amendment 4 and L16.3: only an operator's drain counts against `--retries` | fix, applied |
| A7 | naming drift | `nohup`: ADR 0013 decision 4 and the command map make it a no-op for remote processes and a promotion for local ones; ADR 0036 decision 4 uses it to detach a remote child from a request. | Extend `nohup` in ADR 0013 and the map, or give ADR 0036 another spelling | decide |
| A8 | naming drift | "Checkpoint" is a CRIU image for `pause` (ADR 0008, ADR 0013 decision 9) and a framework checkpoint for `checkpoint:` (ADR 0004 L2.6, ADR 0035); `pause` is gated by the framework annotation, and ADR 0035 lists CRIU images as open; ADR 0013 refuses `pause` on a missing `freeze_max_seconds`, which bounds a freeze. | Decide what `pause` writes and align ADR 0008, ADR 0013 decision 9, L2.6 and ADR 0035 | decide |
| A9 | contradiction | ADR 0030 decision 4 and L34.4: "only `exit` or `kill` releases the allocation"; the same decision and decision 6 list other ends (detach grace, idle, `interactive_max`, wall time, drain, preemption). | Reword: job-control keys never release it; it ends as decision 6 lists | fix, applied |
| A10 | unmarked supersession | ADR 0017 decision 2 defaults the approval timeout to the remaining deadline; rule L18.6 bounds it at 24 h unless set. | Revise decision 2: the lesser of the remaining deadline and the platform bound, marked L18.6 | fix, applied |
| A11 | naming drift | ADR 0017 uses `deadline-from=approval`; ADR 0013's flag table allows `submission` and `start` only. | Add `approval` (set by policy only) to the table | fix, applied |
| A12 | contradiction | ADR 0020 decision 3: a lost local job's receipt has exit 137; the contract has five codes, and `wait` returns one of them. | Record 137 as the raw status, and the contract code (1, reason `session-lost`) as what `wait` returns | fix, applied |
| A13 | contradiction | ADR 0028 decision 9 and L32.9: a writable shared mapping across nodes "is refused with exit 2"; ADR 0013 decision 10: a refusal is exit 3. | Exit 3 | fix, applied |
| A14 | stale | ADR 0008 rule L23.4: "skips the stop-with-checkpoint of amendment 1"; stop-with-checkpoint is amendments 3 and 4. | "amendment 4" | fix, applied |

## Identity, rights and approvals

| Id | Type | Finding | Resolution | Kind |
|---|---|---|---|---|
| B1 | contradiction | ADR 0017 decision 4: a gated stage resumes under the group's service identity; ADR 0037 decision 6: a request is never resumed as the agent's service identity in place of its user, and decision 8 puts requests behind ADR 0017 gates. | Revise ADR 0017 decision 4 inline: a gated request resumes under its re-exchanged delegation | fix, applied |
| B2 | contradiction | ADR 0016 decisions 4 and 5 and ADR 0020 decision 1: a launched process never carries the user's credential; ADR 0036 decision 5: a request's calls carry a credential with the user. Neither ADR 0016 nor 0020 is marked. | Revise ADR 0016 decisions 4 and 5 inline (L40.5) with the request-scoped exception; Note in ADR 0020 | fix, applied |
| B3 | contradiction | ADR 0016 decision 5: `svc:<group>` cannot log in; the same decision and ADR 0017 make an agent session a session logged in as a service identity. | Either service identities may log in as agent sessions, or agents get their own identity kind | decide |
| B4 | unmarked supersession | Answer surfaces: ADR 0016 decision 7 (the member's own session), ADR 0027 decision 8 (an `act=approve` channel, otherwise a session), ADR 0037 decision 8 (an app's screen through the object). | One list of answer surfaces in ADR 0017 decision 5, with marks in ADR 0016 decision 7 and ADR 0027 decision 8 | decide |
| B5 | contradiction | ADR 0017's Declined table refuses chat-button approval and requires the approver's own session, while decision 5 (revised for L31.5) allows `act=approve` channels; decision 5 still requires a session other than the requesting one. | Revise the two Declined rows and that clause | fix, applied |
| B6 | contradiction | ADR 0016 decision 2 refuses grants to a user; ADR 0030's `attach --grant` accepts a user or a group. | Groups only, or an explicit exception in ADR 0016 | decide |
| B7 | contradiction | ADR 0027 decision 4: no event is addressed only to a person; ADR 0030 decision 6 and L34.8 raise `expiring` to the people attached. | Address `expiring` to the owning group, with the attached people subscribed | fix, applied |
| B8 | unmarked supersession | ADR 0017 decision 4: a `page:` route pages the group at once; rule L31.15 and ADR 0027 decision 3: page only with less than `page_before` left. | Revise decision 4 inline to defer to `page_before` | fix, applied |
| B9 | unmarked supersession | ADR 0018 decision 1: a new label key is an amendment there; ADR 0021 writes `convoy.io/fs-excluded.<device>` and the taint `convoy.io/untested`, and decision 9 says no labels on devices. | Amend ADR 0018 decisions 1 and 9 for Convoy-written node labels and taints | fix, applied |
| B10 | stale | ADR 0016's pointer for L34.12 says launches from inside are "the attached person's, never the group's service identity"; the full rule says only that the attached person is the actor. | Reword the pointer | fix, applied |
| B11 | contradiction | ADR 0036 decision 4: a promoted child "needs the request's user to be allowed to own it"; ADR 0016 decision 3: users own nothing, objects belong to groups. | Name the owning group of a promoted child (the agent's) and the actor (the user) | fix, applied |
| B12 | naming drift | Edge values outside ADR 0025's closed lists: ADR 0031 decision 1 uses `identity=device`, `signals=queued` and an `operator=` naming a fleet manager, while ADR 0025 decision 2 and rules L29.5 and L29.14 list `per-user`, `per-group`, `shared` and `platform`, `external`, and rule L29.2 refuses a signal outside the list; ADR 0025's Note on ADR 0031 adds only the `edge` kind and the `contact` field. | Extend ADR 0025 decision 2 and rules L29.2, L29.5 and L29.14 with the edge values, by Note | fix, applied |

## Data and storage

| Id | Type | Finding | Resolution | Kind |
|---|---|---|---|---|
| C1 | contradiction | ADR 0001's artifact id is `sha256(command, toolbox version, env subset, ordered input ids, partition index)`, a recipe hash; ADR 0029 decision 7 verifies outputs "by content id" at their destination, and ADR 0035 decision 2 deduplicates unchanged shards by content id; both need a hash of the bytes. | Two ids in ADR 0001: the recipe id (cache key) and the content id (bytes); say which each later ADR means | decide |
| C2 | unmarked supersession | ADR 0033 decision 9 writes out to the topology's store at a preemption notice; ADR 0035 sends the final writes "to the fastest surviving tier". | Note in ADR 0033, or limit ADR 0035's sentence to checkpoints | fix, applied |
| C3 | contradiction | ADR 0001 amendment 2 (L37.17): a resident artifact is written to the store when read from outside or when its holder ends; ADR 0033 decisions 5 and 6: a read from another domain is a priced copy into the reader's memory, and a holder that exits keeps its claim as `holding`. | Rewrite the L37.17 sentence to match ADR 0033 | fix, applied |
| C4 | contradiction | ADR 0001 and ADR 0029 decision 7: checkpoints go to the topology's store; ADR 0035: the durable tier is whatever `--checkpoint` names. | Decide whether `--checkpoint` must name the topology's store | decide |
| C5 | naming drift | "Staged": a copy on a computer (ADR 0029), the stored form (ADR 0033), and a middle tier that is not durable (ADR 0035). | Rename ADR 0035's middle tier `shared`, and ADR 0033's "staged form" "stored form" | fix, applied: ADR 0033's "staged form" became "stored form" everywhere; ADR 0035's `staged` tier is kept, since it means what ADR 0029 means |
| C6 | naming drift | Data class: `class=restricted` and "the class's retention" are used in ADRs 0029, 0030, 0032, 0033, 0034, 0035 and 0037, cited to ADR 0007 amendment 2, which defines only the retention classes `sensitive` and `sensitive-quarantine`. No ADR defines data classes, their values, where they are set or how they map to retention. | Define data class in one place (an amendment to ADR 0006 or 0007) and point the others at it | decide |
| C7 | contradiction | ADR 0028 decision 9: `/dev/shm` devices are installed by a module and serve several processes, and a store inside one process is not a device; ADR 0032 makes a stream's window a per-process device or `/dev/shm` cache. | Call the window an in-process store, or allow per-process `/dev/shm` devices in ADR 0028 | fix, applied |
| C8 | naming drift | `holding`: a claim state in ADR 0028's note, a process state in ADR 0033; ADR 0028 decision 6's claim states lack it, so a domain could drain while memory is held. | Add `holding` to decision 6 with a mark, and name it one way | fix, applied |
| C9 | contradiction | ADR 0006 rule L8.6: a hold copies an image into `held` or refuses; ADR 0026: a hold pins in place first (protected tag, immutability) and copies only where neither exists. | Revise L8.6 inline | fix, applied |
| C10 | naming drift | `by-id` is keyed by the provider's identifier (ADR 0011 decision 2), yet `/dev/registry/by-id/held` and `/dev/obj/by-id/cas-<topology>` are kinds or roles, and one `held` registry ignores residency. | Make them views (`by-kind/held/<id>`, `by-topology/<t>/cas`), one held registry per residency | decide |
| C11 | naming drift | A large object's content id is "object version id plus size" (ADR 0001, L4.5) and "version id and ETag" (ADR 0032). | One definition, in ADR 0001 under C1 | fix, applied |
| C12 | naming drift | Holding a result is `--retain` (ADR 0006) and `--hold` (rules L26.3, L27.10; ADRs 0012, 0023). Reclassified when the fixes were applied: `--hold` on a read stores its result as an artifact so a replay reads it, while `--retain=<duration>` sets a retention hold, so one cannot replace the other. | Give the first a name that does not say hold (for example `--keep-result`), or make it `--retain` with a stored result | decide |
| C13 | contradiction | ADR 0035 decision 8: pinned and promoted checkpoints are never deleted by retention; the same ADR and ADR 0033 treat the class's retention as a ceiling. | Say whether class retention caps pinned checkpoints | decide |
| C14 | unmarked supersession | ADR 0006: `rm` on a namespace is refused and points to `rmvol --with-data`; rule L6.2: `rm -r` with `--with-data` lists and proceeds; the command map carries both. | Reword L6.2 to name `rmvol --with-data`, or mark the decision revised | fix, applied |
| C15 | naming drift | ADR 0012's example `mkfifo /queue/human-review`; its mounts are under `/queues/`. | `/queues/human-review` | fix, applied |

## Compute, placement and cost

| Id | Type | Finding | Resolution | Kind |
|---|---|---|---|---|
| D1 | naming drift | `--on` pins a stage to a computer (ADR 0025 decision 4) and sets an autoscaling metric on `scale` (ADR 0034 decision 4, ADR 0013 decision 7 as revised by L38.17); the pin is also `@remote`, `@<mount>` and `--engine` (ADR 0003), and ADR 0013's contract table never gained `--on=<path>`. | One pin spelling in ADR 0003, 0025 and the 0013 table; rename the scale metric flag (for example `--metric=`) | decide |
| D2 | contradiction | ADR 0010 rule L4.3: an idle GPU unit scales to zero; ADR 0034 decision 4: the autoscaler is the only writer of a serving unit's count, and idle minimum replicas are priced, not removed. | Limit L4.3 to units that do not scale on load, with a Note to ADR 0034 | fix, applied |
| D3 | contradiction | ADR 0025 decision 5: a unit serving from several regions is one unit per computer; ADR 0034 decision 7: one serving unit's replicas may be placed on any computer in its residency. | Revise ADR 0025 decision 5 inline for L38.9, or restrict ADR 0034 | decide |
| D4 | unmarked supersession | ADR 0014 decision 3: the model may do three things and nothing else; ADR 0024 decision 9 has it propose module instances for a target. | Note and a `scope` value in ADR 0014, or recast ADR 0024's use as `translate` | decide |
| D5 | naming drift | `slo:` is a map of named queries in ADR 0023 decision 5, and a priority class in ADR 0034 decisions 1 and 7. | A separate key for serving priority in ADR 0034 | fix, applied |
| D6 | contradiction | ADR 0021 decision 4: a reset GPU that passes its probe returns; decision 7: a controller-set exclusion is lifted after the probe passes twice. | Twice in both, or exempt the reset case | fix, applied |
| D7 | contradiction | ADR 0030 decision 7: a bounded wait for an allocation ends with exit 3; ADR 0023 and ADR 0024 end bounded waits with 2. | Exit 2, under theme 1 | fix, applied |
| D8 | contradiction | ADR 0025 decision 4 ranks candidates by price band; decision 9 never converts allocation units to money without a platform rate. | Say how candidates in different units rank (a rate, or start time only, printed) | decide |
| D9 | contradiction | ADR 0003 amendment 1: with no local candidate the stage runs on the cwd's computer; ADR 0025 decision 4 ranks all remaining computers. | One rule, stated in ADR 0025 decision 4 | decide |
| D10 | naming drift | ADR 0014: completion counters under `/sys/cost/session/completion` (decision 6, L14.1) and `/sys/session/<id>/completion/` (decision 8). | One path | fix, applied |
| D11 | unmarked supersession | ADR 0002's annotation database gains `serve:` (ADR 0034) and `slo:` (ADR 0023) without a pointer in ADR 0002. | Pointer lines in ADR 0002 | fix, applied |
| D12 | naming drift | A computer's `price` is its compute price model (ADR 0025 decision 2) and, for edge, a price per link class (ADR 0031 decision 1), which duplicates the `contact` field. | Link prices in `contact` only; edge gets a compute price model | fix, applied |
| D13 | naming drift | "Settled": a metered line reconciled later against the billing export (ADR 0010 rule L7.2), and what a receipt does at the end of a run (ADR 0025 decision 9, L29.6). | ADR 0025 "records"; "settled" kept for L7.2 | fix, applied |

## What this changes

Applied on 2026-12-12: 37 entries, in 29 ADRs (0001 to 0004, 0006, 0008, 0010, 0012 to 0014, 0016 to 0021, 0023, 0025 to 0036), the command map, the findings register, the roadmap and stories US-37, US-38 and US-41; each ADR's status line says it was revised by this pass. ADR 0010 gained an index of all 67 platform defaults by the ADR that defines them (M2).

Decided and applied on 2026-12-12: theme 1, exit codes (A2, A3, A4).

Open: the 20 entries marked **decide**. The six themes above are where to start, since one decision each settles most of them. After them, the ADRs with no remaining entry are candidates for `Accepted`, starting with 0005, 0009, 0015 and 0022, which depend only on M1.
