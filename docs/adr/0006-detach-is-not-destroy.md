# ADR 0006: Detach is not destroy: umount, kill and rm never delete data

**Status:** Accepted · 2026-12-13, after the consistency pass (`docs/consistency-pass.md`) · proposed 2026-11-08 · revised 2026-12-12 by the consistency pass (`docs/consistency-pass.md`), marked inline · amendment 3 added 2026-12-12 by the consistency pass (C6, C13) · status word aligned to Draft 2026-12-13 (consistency pass M4) · revised 2026-12-13 by the consistency pass's decided entries, marked inline
**Supersedes / relates to:** docs/debate-review.md (disk verbs); docs/stories.md story 9

## Context

A research note mapped `umount` to PVC deletion. Deleting a claim on a Delete reclaim policy wipes the disk. Kubernetes' PVC-protection finalizer does not refuse deletion; it defers it silently until the last pod exits.

## Decision

`umount` edits the session mount table and affects only future processes. `kill` scales compute to zero and retains volumes. `rm` on a volume or namespace is refused and points to a destructive verb (`rmvol`, with `--with-data` for namespaces) that checks in-use via the volume→pods index, snapshots first by default, and asks for confirmation.

## Consequences

Volumes outlive processes and must appear in `df` with a cost column and a retention policy. Scale-down of StatefulSets must state what claims are retained.

Amendment note 2026-11-08: `scale` down on a unit with per-replica volumes delegates to the operator or refuses, and in every case retains the volumes (docs/walkthroughs.md, gap G6).

## Amendment 1 · 2026-11-08 · retention classes and legal hold (walkthrough 8)

**Context.** The artifact store fills unless something is garbage-collected, and the decision above says nothing about what GC may delete. A regulated workload needs its receipts, artifacts and the exact toolbox image kept for years and reproducible on demand.

**Decision.** Every receipt and artifact carries a retention class, defaulting to the platform's (ADR 0010). `--retain=<duration>` on a process sets a hold on its receipt, its output artifacts, the input artifacts they reference and the toolbox image digest they pin. GC, `rm`, `rmvol` and image-registry pruning refuse to break a hold and say so. `replay <pid> --verify` re-executes from content ids with the pinned image and reports whether the output content ids match (the hashes of the bytes; revised 2026-12-12, consistency pass C1).

**Consequences.** Holds pin images, so the registry must be part of the artifact store's GC scope or the hold is incomplete. `du` on `/artifacts` shows held bytes separately with their monthly cost. See docs/walkthroughs.md, gap G9.

Note · 2026-11-10: a held artifact that contains a leaked secret is quarantined (readers narrowed, never a cache hit), never deleted or rewritten; ADR 0007 amendment 5 refuses `--purge` on it and names the hold.

## Amendment 2 · 2026-11-09 · a hold extends to inputs (user story US-08, L8.3)

**Context.** Amendment 1 holds a process's receipt, outputs, the input artifacts they reference and the toolbox digest. Inputs that live in external stores (an object store prefix, a topic's offset range, a table) are not artifacts; they can change or vanish, and a hold on outputs alone does not make `replay --verify` possible in year three.

**Decision.** `--retain` extends to external inputs in one of two ways, chosen per device and printed by `explain --retain` with its monthly price: a copy of the input closure into the held artifact store of the stage's residency (ADR 0001 amendment 2), or an object lock on the device for the hold's duration where the device supports one (`caps: object-lock`). A topic's offset range is always copied (ADR 0012 decision 3). The receipt records which mechanism held each input and where. A hold that can do neither is refused with the reason, before the run.

**Consequences.** The held closure is complete, so `replay` under a later identity needs read on the held store or the locked objects and nothing else (US-08, L8.5). The cost of a hold is dominated by its inputs for large reads, which is why the price is printed first.

## Amendment 3 · 2026-12-12 · a class is a retention and a handling (consistency pass C6, C13)

**Context.** Amendment 1 gave every receipt and artifact a retention class. ADR 0007 amendment 2 added `sensitive` and `sensitive-quarantine`, rule L1.5 `partial`, ADR 0020 `session` and ADR 0022 `worktree`. ADRs 0029, 0030 and 0032 to 0037 mark mounts `class=restricted`, give data handling rules by class and cite "the class's retention", but no record said what a class holds, where it is set or how an output gets one (consistency pass C6). ADR 0035 kept pinned and promoted checkpoints past the class's retention while treating that retention as a ceiling (C13).

**Decision.**

1. **A class is a retention and a handling.** A class is an entry in the platform profile (ADR 0010) with a retention, how long a receipt, artifact or record of the class is kept after its process ends or its last use, and a handling: who beyond the owning group may read it, whether copies outside the artifact store (windows, caches, offloaded memory, staged copies, conversation memory) are encrypted, whether it may be shared across groups, whether it may be staged to a computer that does not enforce per-group isolation, and whether what leaves its device is scrubbed (ADR 0007 amendment 5). A class may declare `hold_max`.
2. **The built-in classes.** `partial` (rule L1.5), `session` (ADR 0020), `worktree` (ADR 0022), `sensitive` and `sensitive-quarantine` (ADR 0007 amendment 2), and `restricted`: encrypted outside the store, never shared across groups, staged only where isolation is enforced, scrubbed when it leaves its device, at the platform's retention. The profile lists classes in order of handling, least strict first; the built-in order is `partial`, `session`, `worktree`, `sensitive`, `restricted`, `sensitive-quarantine`. A platform may add classes and lengthen or shorten retentions; it may not weaken a built-in's handling.
3. **A mount sets the class; an output inherits it.** A mount sets the class of what is read through it with `class=<name>`, beside `residency=` (ADR 0011 amendment 3). An output carries the strictest handling among its inputs' classes and any class the process sets (`sensitive` after a secret mount, `partial`, `sensitive-quarantine`), at the shortest retention among them; the receipt names both. `explain` prints each stage's class and where it came from, and `ls -l` shows it.
4. **A hold outlives the class's retention.** `--retain` (amendment 1), a pin for a read (ADR 0026 decision 6) and a promotion for release (ADR 0035 decision 7) are holds: GC refuses to break them, and `ls` and `du` show held bytes past their class's retention with their monthly cost. A hold longer than its class's `hold_max` needs the approval of the owning group (ADR 0017). Memory is not a hold: a resident artifact is released or written out at its class's retention (ADR 0033 decision 10), and only its stored form can be held.

**Consequences.** "Retention class" and "class" are one thing, and every "class's retention" in the later ADRs reads from decision 1. Restricted data inherits its handling through every stage, so a checkpoint, a cache, a window or a request's state of restricted inputs is restricted without saying so. A held checkpoint of restricted data stays restricted while it is held. The class table is in the platform defaults index of ADR 0010.

## Rules · 2026-11-09 · from the user-story probes

Each line is a `rule` finding from `docs/user-stories/README.md` written here as decided; the story holds the reasoning.

- **L1.5** (US-01) retention class `partial`, default seven days, marked in `ls -l /artifacts` and priced in the receipt.
- **L5.6** (US-05) the session pre-creates PVCs named `<pid>-<index>` and mounts them by index through the downward API; they are retained on restart and on `kill` (ADR 0006); M3 exit criterion gains this case.
- **L6.2** (US-06) `rmdir` refuses a non-empty namespace; `rm -r` on a namespace is refused and points to `rmvol --with-data`, which lists everything that would be lost (revised 2026-12-12, consistency pass C14), and, for namespaces with volumes, a second approval (US-03 L3.1); reclaim policy Retain is the platform default.
- **L8.6** (US-08) holds pin the image by digest in place, by a protected tag or the provider's immutability, and copy it into a platform-held registry device (`/dev/registry/by-kind/held/<id>`, one per residency, the one in the hold's residency; revised 2026-12-13 by consistency pass C10) only where neither exists, refusing when no held registry exists either (ADR 0026; revised 2026-12-12, consistency pass C9).
  Note · 2026-11-13: the draft [ADR 0026](0026-a-registry-is-a-device-a-tag-is-a-name-for-a-digest.md) makes `held` one kind of registry device and pins every digest a hold covers, a receipt within retention names or a unit runs (decision 6).
- **L11.4** (US-11) `explain --retain` prices the copy per month in the band.
- **L26.3** (US-26) `--retain=<duration>` on a telemetry read keeps its result, an artifact like every read's, under a hold for that long, so a later `replay` reads the held copy rather than a store that has since downsampled (full rule in ADR 0023; revised 2026-12-13, decided by consistency pass C12).
- **L27.9** (US-27) `umount` or decommission of a store with holds is refused, naming each hold; `hold move <store>` copies held artifacts to a store with `caps: object-lock` or `bucket-lock`, sets the target lock to the original expiry, verifies content ids, and records the chain of custody (source, target, checksums, times, actors) in the hold's receipt.
- **L28.5, L28.6** (US-28) a plan may not destroy or replace a data-holding resource the change did not name; a partial apply registers `iac: partial` and is priced until completed or removed (full rules in ADR 0024).
- **L30.3, L30.4** (US-30) `rm` of a digest pinned by a running unit, a receipt within retention or a hold is refused; lifecycle policies that would expire a pinned digest are reported and the digest protected first (full rules in [ADR 0026](0026-a-registry-is-a-device-a-tag-is-a-name-for-a-digest.md)).
- **L31.17** (US-31) a hold, a branch unit, a lend or a grant raises `expiring` to its owning group before it lapses (full rule in [ADR 0027](0027-convoy-tells-a-group-about-its-own-objects.md)).
- **L33.3, L33.7** (US-33) staged copies are kept past `stage_keep` only under a hold (full rules in [ADR 0029](0029-a-computers-file-systems-are-in-its-contract-staging-is-a-planned-copy.md)).
- **L35.3, L35.8** (US-35) an edge device keeps its outputs until they are delivered; a replaced device's undelivered outputs are listed as at risk, never discarded (full rules in [ADR 0031](0031-an-edge-computer-is-reached-by-contact-and-known-by-what-it-delivers.md)).
- **L37.4, L37.13** (US-37) a holder's exit status is recorded while it is `holding`; any recomputation of a resident artifact is a step in the receipt (full rules in [ADR 0033](0033-a-resident-artifact-is-held-in-a-domain-and-written-out-before-it-goes.md)).
- **L38.4** (US-38) a serving unit's cached weights are cache entries on the node, not volumes retained per replica (full rule in [ADR 0034](0034-a-serving-unit-loads-pinned-weights-answers-before-it-is-routed-and-is-metered-per-caller.md)).
- **L39.4, L39.11** (US-39) a checkpoint attempt's uncommitted shards end with it; pinned and promoted checkpoints outlive the run's retention (full rules in [ADR 0035](0035-a-checkpoint-is-committed-by-its-manifest-and-restored-only-when-it-verifies.md)).
- **L40.4** (US-40) conversation memory is deleted at its class's retention or on its user's deletion request (full rule in [ADR 0036](0036-a-request-carries-its-contract-and-its-user-across-units.md)).
- **L41.12** (US-41) a suspended request's state is kept at its class's retention and deleted at the request's end plus that retention (full rule in [ADR 0037](0037-a-request-that-waits-is-held-by-the-controller-and-resumes-as-it-began.md)).
- **L42.11, L42.14** (US-42) an edge computer's residency is its contract's, with delivery held on location where the class requires; its only copies are drained before it is removed, and wiped past their class's retention unless held (full rules in [ADR 0031](0031-an-edge-computer-is-reached-by-contact-and-known-by-what-it-delivers.md)).
