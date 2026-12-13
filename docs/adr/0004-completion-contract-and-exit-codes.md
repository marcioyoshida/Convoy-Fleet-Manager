# ADR 0004: A process converges or it does not; exit codes come from a completion contract

**Status:** Accepted · 2026-12-13, after the consistency pass (`docs/consistency-pass.md`) · proposed 2026-11-08 · amendment 1 revised 2026-11-14 and 2026-12-12 with user-story findings L32.4 and L39.17, marked inline · amendment 3 revised 2026-12-12 with user-story finding L40.17, marked inline · revised 2026-12-12 by the consistency pass (`docs/consistency-pass.md`), marked inline · status word aligned to Draft 2026-12-13 (consistency pass M4) · revised 2026-12-13 by the consistency pass's decided entries, marked inline · amendment 3 marked 2026-12-13 after acceptance with user-story finding L42.1
**Supersedes / relates to:** docs/pipeline-compiler.md §7; docs/debate-review.md §6

## Context

Kubernetes objects do not exit. Distributed work ends partly done. No research note defined what happens when 3 of 1000 partitions fail or when a budget runs out.

## Decision

Every plan carries a contract: best case, floor (`--min-success`), retries per partition, deadline, budget. Exit codes: 0 best case; 0 with a degraded flag when only the floor was met; 1 floor unreachable, with fail-fast cancellation of remaining work; 2 deadline or budget exceeded after the declared action ran; 3 policy denied. `pipefail` is on by default. `&&` requires code 0 without the degraded flag unless `--accept-degraded`.

## Consequences

Maps to Job `successPolicy`, `backoffLimitPerIndex`, `activeDeadlineSeconds` (Kubernetes 1.31+). Fail-fast is done by the session; Kubernetes does not do it. Every emitted Job ignores `DisruptionTarget` in its `podFailurePolicy` so preemption never burns the floor.

Amendment note 2026-11-09: the complete table of contract flags, shared by `run`, `batch`, `explain` and `cron`, and the subjects of `wait` (five since 2026-12-12, consistency pass A1), are drafted in ADR 0013 decisions 4 and 5. The degraded channel (L9.5) and contract inheritance to child processes (L7.3) are decided in amendments 2 and 3 below.

## Amendment 1 · 2026-11-08 · gang contract (walkthrough 5)

**Context.** The contract above assumes partitions are independent: a floor below 100 % is meaningful and a failed index can be retried alone. Distributed training (torchrun, MPI), and any workload whose members share a collective, are all-or-nothing: one dead rank stalls every other rank, and recovery is a restart of the whole group from the last checkpoint.

**Decision.** `--gang` is a contract flag. It sets the floor to 100 % and refuses `--min-success`; it replaces per-index retry with restart-the-group-from-checkpoint, counted against `--retries` as one; it requires all-or-nothing queue admission (Kueue). Preemption of one member still does not count against retries (`DisruptionTarget` ignored), but it triggers a group restart rather than a single-index restart. Deadline and budget are unchanged. A gang with `--domain` ([ADR 0028](0028-memory-has-a-distance-and-a-domain-is-claimed-whole.md)) that loses members of its domain restarts from its checkpoint in any healthy domain that can hold it, or at `--shrink-to=<n>` where the program's annotation says it can restart smaller; if none can before the deadline, the process ends with exit 2, and the receipt names the domain and the excluded components (revised 2026-11-14, L32.4; exit 2, not 3, decided 2026-12-12 by consistency pass A2); a gang that no domain in the inventory could ever hold is refused at plan time with exit 3. The checkpoint a gang restarts from, its last good checkpoint, is the newest committed checkpoint that verifies against its manifest by content id and step ([ADR 0035](0035-a-checkpoint-is-committed-by-its-manifest-and-restored-only-when-it-verifies.md) decisions 3 and 5), read from the nearest tier that holds a verified copy, never a pointer the program writes; the receipt names it and any newer checkpoint it rejected, and why (revised 2026-12-12, L39.17).

**Consequences.** Maps to a JobSet with `failurePolicy` restart-all and `successPolicy` all, or to an Indexed Job with `podFailurePolicy` action `FailJob` plus a session-driven relaunch from the checkpoint path. Exit codes are unchanged; a gang that exhausts `--retries` exits 1 with the last failing rank in the receipt. See docs/walkthroughs.md, gap G4.

## Amendment 2 · 2026-11-09 · the degraded channel (user story US-09, L9.5)

**Context.** The decision gives exit 0 with a degraded flag when only the floor was met, and `&&` honours the flag. Nothing else does: `$?` is 0, so `fuser … | wc -l` on a partial fleet listing, or any script, reads a partial result as a complete one. The flag has no POSIX channel.

**Decision.** Degraded status is written to `/sys/proc/<pid>/degraded` (the partitions or members that failed, and why) and exported to the next stage of a pipeline and to the shell as `CONVOY_DEGRADED=<pid>`. A session option `set -o nodegraded` turns a degraded 0 into exit 1; it is on by default in non-interactive `batch` and `cron` and off at an interactive prompt. Destructive verbs (`secret retire`, `rm`, `rmvol`, `seek`, `kill` with a list argument) refuse list input whose producer exited degraded, and print the producer's pid and the `nodegraded` spelling. `wait` returns the flag the same way.

**Consequences.** A script written without knowing about the flag fails closed under `batch` instead of acting on a partial list. Interactive users keep POSIX `$?` and see the flag in the prompt and in `ps`. ADR 0013 decision 5 carries the spelling.

## Amendment 3 · 2026-11-09 · the contract is inherited (user story US-07, L7.3)

**Context.** Budget and deadline bind the process that declared them and no other. An agent running under `--budget=50` that calls `batch` spawns a child with no budget and spends past its parent's. The process tree does not inherit the contract.

**Decision.** Budget and deadline are inherited like cgroup limits. A child process's budget and deadline are capped by the parent's remaining budget and remaining time at the moment the child is created; a child that asks for more is refused with exit 3 and the parent's remaining figures. `ps --tree` and the parent's receipt sum the tree, so the parent's budget binds on its own spend plus its descendants'. Retries and group restarts are children for this purpose. A process launched from inside an interactive process inherits its budget but not the deadline the interactive process's own limits set ([ADR 0030](0030-an-interactive-process-holds-a-computer-while-someone-is-attached.md) decision 9, revised 2026-12-13 by L42.1). Identity and residency inherit the same way (ADR 0011 amendment 3). The same inheritance covers requests across units: a call made for a request ([ADR 0036](0036-a-request-carries-its-contract-and-its-user-across-units.md) decision 2) carries the request's remaining budget and deadline, its user, class and residency, and the called unit's work for it is a child of the request, capped by what is left and ended at its deadline (revised 2026-12-12, L40.17). A request that suspends ([ADR 0037](0037-a-request-that-waits-is-held-by-the-controller-and-resumes-as-it-began.md) decision 3) takes its wait deadline in place of its caller's connection deadline; when a Convoy process made the call, the request stays in that process's tree, so its wait deadline and its spend remain capped by the caller's remaining time and budget, and only a request from a caller outside Convoy, which has a connection deadline and no contract, is bounded by `request_wait_max` alone (revised 2026-12-13, L41.13, decided by consistency pass A5).

**Consequences.** Metered spend declared by a child (ADR 0004 budget over compute plus declared metered spend) counts against the parent at the moment it is declared. A parent that is cancelled on budget cancels its tree with the same fail-fast rule as partitions. `explain` prints the inherited ceiling for any line run from inside a process.


Note · 2026-11-14: the draft [ADR 0028](0028-memory-has-a-distance-and-a-domain-is-claimed-whole.md) lets a gang carry `--domain=<kind>`, admitted only inside one domain; a restart after the domain loses members goes to any healthy domain that can hold the gang (decision 4, through L32.4's revision of amendment 1, applied; reworded at acceptance, 2026-12-13); `--domain` is not inherited under amendment 3 (decision 5).

Note · 2026-11-14: the draft [ADR 0032](0032-a-stream-reads-a-pinned-manifest-through-a-window.md) writes every stream's position with each checkpoint, so amendment 1's gang restart resumes its streams exactly, and counts shards read and skipped against the floor under amendment 2 (decisions 6, 7).

Note · 2026-11-14: the draft [ADR 0033](0033-a-resident-artifact-is-held-in-a-domain-and-written-out-before-it-goes.md) applies amendment 2's floors to resident artifacts that lose a part (`EIO`, never zeros) and has a gang restarted under amendment 1 re-import a resident artifact rather than recompute it (decisions 4, 8).

Note · 2026-12-11: the draft [ADR 0035](0035-a-checkpoint-is-committed-by-its-manifest-and-restored-only-when-it-verifies.md), through L39.17's amendment of amendment 1 (applied; reworded at acceptance, 2026-12-13), defines the last good checkpoint as the newest committed checkpoint that verifies against its manifest, read from the nearest verified copy; `--shrink-to` restarts reshard only where the format declares it can, and an old last commit is the degraded channel of amendment 2 (decisions 5, 6).

Note · 2026-12-12: the draft [ADR 0036](0036-a-request-carries-its-contract-and-its-user-across-units.md), through L40.17's amendment of amendment 3 (applied; reworded at acceptance, 2026-12-13), carries the inherited contract (remaining budget, deadline, user, class, residency) on every call a request makes between units, so a called unit's work for the request is a child of it (decision 2).
## Rules · 2026-11-09 · from the user-story probes

Each line is a `rule` finding from `docs/user-stories/README.md` written here as decided; the story holds the reasoning.

- **L1.3** (US-01) the planner computes the effective floor per stage from downstream classes and refuses a `--min-success` that a fan-in cannot honour (exit 3 at plan time).
- **L2.6** (US-02) annotation `checkpoint: none` makes `--on-budget=pause` and `--on-deadline=pause` a plan-time refusal; the default for such executables is `cancel` and `explain` says so.
- **L4.4** (US-04) `explain` warns when fail-fast can cancel independent siblings; `--keep-going` runs every index and exits 1 with the failed list; platforms may set it as the `xargs -P` default.
- **L5.1** (US-05) `--gang` requires `--checkpoint` on a zone-independent device (object store or RWX); the planner refuses a per-replica PVC path for checkpoints; `explain` prints the rule.
- **L5.5** (US-05) the deadline counts from submission by default, queue and pause time included; `--deadline-from=start` opts out; `explain` prints the choice and the queue estimate.
- **L7.4** (US-07) the annotation `transient_exit_codes` (or the package's declaration) marks attempts that do not burn the floor but do burn deadline and budget; the receipt counts attempts per index.
- **L8.4** (US-08) wall-clock deadlines are read in the session's `TZ`; receipts store UTC and the zone; `crontab` sets `timeZone`.
- **L8.7** (US-08) `caps: alerting` is required for `page:` actions; absence is a plan-time refusal.
- **L23.11** (US-23) a restart caused by a node health action (ADR 0021) or by the platform's node repairer counts as an infrastructure retry, separate from `--retries`, within the platform's `infra_retries` bound; `explain` prints both bounds and the receipt lists the faults that spent each infrastructure retry.
- **L26.10** (US-26) a telemetry read whose result spans stores names the stores it could not read and is degraded (full rule in ADR 0023).
- **L29.4, L29.10, L29.12, L29.13** (US-29) a scheduler's requeue is a new attempt, never a retry; the remaining deadline compiles into an external scheduler's time limit; throttled and dropped function invocations count as failures; a process on an unreachable computer is `unknown`, never `failed` (full rules in [ADR 0025](0025-a-computer-is-a-device-kubernetes-is-one-driver.md)).
- **L31.3, L31.14** (US-31) a notify verb exits 0 on the channel's acceptance, not on delivery; `--notify` on a process applies to its tree and children roll up into the root's event (full rules in [ADR 0027](0027-convoy-tells-a-group-about-its-own-objects.md)).
- **L32.2, L32.10, L32.15** (US-32) a gang with `--domain` is never split across domains; checkpoints never go to a volatile device without backing; `--domain` and `--gang` are not inherited, and a child may name `--domain=@parent` (full rules in [ADR 0028](0028-memory-has-a-distance-and-a-domain-is-claimed-whole.md)).
- **L33.5, L33.7** (US-33) a stage succeeds only when its outputs are verified at their destination; staged copies and per-process file systems are removed after `stage_keep` however the process ends (full rules in [ADR 0029](0029-a-computers-file-systems-are-in-its-contract-staging-is-a-planned-copy.md)).
- **L34.12** (US-34) a process launched from inside an interactive process inherits its contract and outlives it (full rule in [ADR 0030](0030-an-interactive-process-holds-a-computer-while-someone-is-attached.md)).
- **L35.2, L35.7, L35.13** (US-35) a fan-out over edge computers has a floor and a deadline with per-device states; a signal to a device out of contact is queued; edge children count deadlines in contacts (full rules in [ADR 0031](0031-an-edge-computer-is-reached-by-contact-and-known-by-what-it-delivers.md)).
- **L36.4, L36.8, L36.13** (US-36) a gang restart resumes each stream's position from the checkpoint; shards skipped count against the floor; a stream's partitions are recorded (full rules in [ADR 0032](0032-a-stream-reads-a-pinned-manifest-through-a-window.md)).
- **L37.4, L37.8, L37.16** (US-37) a holder that exits with importers is `holding` until release; a lost part of a resident artifact is `EIO` under the floor; a preemption notice writes out what fits (full rules in [ADR 0033](0033-a-resident-artifact-is-held-in-a-domain-and-written-out-before-it-goes.md)).
- **L38.13, L38.15** (US-38) a caller's calls to a serving unit count in its inherited token budget; a multi-accelerator replica is a gang that leaves the route when a member fails (full rules in [ADR 0034](0034-a-serving-unit-loads-pinned-weights-answers-before-it-is-routed-and-is-metered-per-caller.md)).
- **L39.7, L39.8, L39.10, L39.13, L39.14, L39.15** (US-39) a gang restores the newest committed checkpoint that verifies, from the nearest verified copy, within a deadline that counts the restore; an old last commit is degraded; a restart from step 0 when a checkpoint was expected is refused; `--checkpoint` is not inherited; resharding needs the format's say (full rules in [ADR 0035](0035-a-checkpoint-is-committed-by-its-manifest-and-restored-only-when-it-verifies.md)).
- **L40.8, L40.13, L40.16** (US-40) a request answered by a fallback model is degraded; calls made for a request carry its remaining deadline and budget; retried writes reuse an idempotency key (full rules in [ADR 0036](0036-a-request-carries-its-contract-and-its-user-across-units.md)).
- **L41.4, L41.13** (US-41) a suspended request's deadline becomes its declared wait deadline, inherited by children it starts afterwards; at it, its waits, children and holds end (full rules in [ADR 0037](0037-a-request-that-waits-is-held-by-the-controller-and-resumes-as-it-began.md)).
- **L42.18** (US-42) a fan-out to edge computers that ends withdraws the desired state of the devices it did not reach, and the receipt lists them (full rule in [ADR 0031](0031-an-edge-computer-is-reached-by-contact-and-known-by-what-it-delivers.md)).
