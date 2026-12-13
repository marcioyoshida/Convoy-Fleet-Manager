# ADR 0001: A pipe is a staged, content-addressed artifact

**Status:** Draft · 2026-11-08 · amendment 2 revised 2026-11-14 with user-story findings L33.13 and L37.17, marked inline · revised 2026-12-12 by the consistency pass (`docs/consistency-pass.md`), marked inline · status word aligned to Draft 2026-12-13 (consistency pass M4) · revised 2026-12-13 by the consistency pass's decided entries, marked inline
**Supersedes / relates to:** docs/pipeline-compiler.md §1, §4, §8.5; ADR 0009

## Context

A Unix pipe is a kernel buffer with backpressure between co-located processes. Between pods there is no kernel. The research notes proposed event streams, object-store FIFOs and mesh sockets at different points.

## Decision

Every stage output is an artifact with two ids (revised 2026-12-12, decided by consistency pass C1). Its **artifact id** is `sha256(command, toolbox version, env subset, ordered input ids, partition index)`, where the input ids are the artifact ids of upstream stages and the content ids of sources: it is the recipe, the cache key, and the name of the output in plans and receipts. Its **content id** is the sha256 of its bytes, recorded when it is written: it is what verification, deduplication, staged copies, caches keyed on data and `replay --verify` compare. An object Convoy reads from a store and did not write has a content id resolved at plan time: the sha256 of its bytes for a small object, the store's version id and ETag for a large one, and the receipt marks which (rule L4.5); everything Convoy writes has a sha256. A deterministic stage rerun on the same inputs has the same artifact id and, when it is reproducible, the same content id; a non-deterministic one (amendment 1) has the same artifact id and a new content id each run. Stages read artifacts and write artifacts. Live streams are opt-in (`|=`), lose caching and replay, and `explain` prints that.

## Consequences

Reruns skip unchanged stages. A downstream restart loses nothing. Small outputs are inlined at runtime, never decided at compile time. Object storage is never treated as a FIFO: an object is invisible until its upload completes.

## Amendment 1 · 2026-11-08 · non-deterministic commands (walkthrough 7)

**Context.** The artifact id is a function of command, toolbox, env subset, input ids and partition. An LLM call, a random sample, or a command that reads a clock produces different output from identical inputs. A cache hit on such a stage would silently replay a previous run.

**Decision.** The annotation database gains `deterministic: false`. The planner salts the id of such a stage with the pid, so the artifact is stored and the receipt records its lineage, but it is never served as a cache hit. `explain` marks the stage `no-cache`. A user may force reuse of a specific prior artifact by naming its id as an input, which is an explicit choice recorded in the receipt.

**Consequences.** Downstream deterministic stages still cache against the salted id, so a rerun of the pipeline recomputes the non-deterministic stage and everything after it, and nothing before it. See docs/walkthroughs.md, gap G7.

## Amendment 2 · 2026-11-09 · the artifact store is a device per topology (user story US-08, L8.1)

**Context.** Every non-local pipe, every receipt and every log lives in the artifact store, and the decision above never placed it. A single global store moves every intermediate artifact out of the region a regulated workload is confined to, which breaks residency for the pipeline even when its inputs and outputs are in-region.

**Decision.** The artifact store is a device class listed as `/dev/obj/by-topology/<topology>/cas` (ADR 0011 amendment 2; a view, revised 2026-12-13 by consistency pass C10), one device per topology the platform serves. The planner selects, for every stage, a store within the stage's residency (the intersection of the `residency=` options of the mounts the stage touches, ADR 0011 amendment 3) and refuses the plan when no such store exists, naming the stores it considered. The receipt names the store of every artifact. A session pod serving a residency-bound mount runs in that region or holds no artifact data itself; which of the two the platform chose is printed by `explain` as a default. Artifacts passed between stages of one process tree placed on the same computer may stay on that computer's own file system ([ADR 0029](0029-a-computers-file-systems-are-in-its-contract-staging-is-a-planned-copy.md) decision 7), keyed by content id and bounded by the file system's declared purge; only the tree's declared outputs, checkpoints and receipts go to the topology's store, and the receipt names the file system that held each intermediate artifact (revised 2026-11-14, L33.13). A checkpoint goes to the device `--checkpoint` names when it names one, which may be any store device in the process's residency; the topology's store is the default and the durable tier when none is named ([ADR 0035](0035-a-checkpoint-is-committed-by-its-manifest-and-restored-only-when-it-verifies.md) decision 4; revised 2026-12-13, decided by consistency pass C4). An artifact's store may also be a memory domain's GPU memory, as a volatile tier under the same content id as its stored form ([ADR 0033](0033-a-resident-artifact-is-held-in-a-domain-and-written-out-before-it-goes.md) decision 1): the planner may keep an artifact resident between stages of one process tree, or between processes of one group, placed in one domain, and writes it to the topology's store when it leaves the domain or when it is at risk (a preemption notice, a lost part, the end of its hold); a holder that exits keeps its claim as `holding` (ADR 0033 decision 6), and an importer in another domain reads a priced copy into its own memory or the stored form (ADR 0033 decision 5); the receipt names the domain that held it (revised 2026-11-14, L37.17; revised 2026-12-12, consistency pass C3).

**Consequences.** Content ids are unchanged, so a cache hit is still a cache hit within a store; the same id in two stores is two copies, and a cross-topology stage reads from the store its input is in and writes to the store its residency permits, with the egress line priced. ROADMAP M4 gains the per-topology store and M8 the device entries.


Note · 2026-11-14: the draft [ADR 0029](0029-a-computers-file-systems-are-in-its-contract-staging-is-a-planned-copy.md) stages inputs by content id from a pinned source, treats staged copies as cache entries verified before use, and, assuming L33.13 revises amendment 2, keeps artifacts between stages of one tree on the computer's own file system (decisions 4, 5 and 7).

Note · 2026-11-14: the draft [ADR 0032](0032-a-stream-reads-a-pinned-manifest-through-a-window.md) extends `|=` from a live channel between stages to a read of a device's pinned manifest, and refuses a plain `|` whose source read exceeds `stage_max` with the `|=` spelling (decision 1).

Note · 2026-11-14: the draft [ADR 0033](0033-a-resident-artifact-is-held-in-a-domain-and-written-out-before-it-goes.md), assuming L37.17 revises amendment 2, adds a volatile tier to the store in a memory domain's GPU memory, under the same content ids: an artifact may stay resident between stages of one tree or one group in one domain, and is written to the topology's store before it leaves (decisions 1, 6).

Note · 2026-12-11: the draft [ADR 0035](0035-a-checkpoint-is-committed-by-its-manifest-and-restored-only-when-it-verifies.md) stores checkpoint shards by content id and commits a checkpoint by a manifest of their ids written last; a shard unchanged since the previous checkpoint is referenced, not written again (decisions 2, 3).
## Rules · 2026-11-09 · from the user-story probes

Each line is a `rule` finding from `docs/user-stories/README.md` written here as decided; the story holds the reasoning.

- **L1.1** (US-01) annotated commands hash their declared `env` list; `unknown` commands and executables hash the whole environment minus a platform-declared volatile list (`PWD`, `OLDPWD`, `CONVOY_PID`, `_`, `SHLVL`); `type` and `explain --cache` print the subset; a cache hit names the subset in the receipt.
- **L4.5** (US-04) the fileserver resolves every path argument to a content id at plan time, by sha256 for small objects and by object version id and ETag for large ones, as ADR 0032 pins them (revised 2026-12-12, consistency pass C11), and the receipt says which.
- **L30.9** (US-30) a copy of an image between registries keeps its content id and carries its referrers, or is refused (full rule in [ADR 0026](0026-a-registry-is-a-device-a-tag-is-a-name-for-a-digest.md)).
- **L32.10, L32.14** (US-32) a checkpoint or pipe artifact is never written to a volatile `/dev/shm` device without backing; spill and shuffle files are bounded, owned by the process and removed when it ends (full rules in [ADR 0028](0028-memory-has-a-distance-and-a-domain-is-claimed-whole.md)).
- **L33.2, L33.9, L33.10, L33.18** (US-33) staged copies are cache entries verified by content id before use; transfers resume per file and a stage starts on a verified manifest; a stage-out ships only what the process wrote; stage-in reads a pinned snapshot (full rules in [ADR 0029](0029-a-computers-file-systems-are-in-its-contract-staging-is-a-planned-copy.md)).
- **L34.7, L34.18** (US-34) what an interactive process writes carries its recorded inputs and the lineage `interactive`, and is never a cache hit (full rules in [ADR 0030](0030-an-interactive-process-holds-a-computer-while-someone-is-attached.md)).
- **L36.3, L36.4, L36.7, L36.18, L36.19** (US-36) a plain pipe above `stage_max` is refused with the `|=` spelling; a stream's position is in each checkpoint; window entries and manifests use the store's content ids; an unpinned shuffle seed makes a stage non-deterministic (full rules in [ADR 0032](0032-a-stream-reads-a-pinned-manifest-through-a-window.md)).
- **L37.2, L37.3, L37.7, L37.13** (US-37) resident artifacts are registered in the artifact index, immutable once published, read from outside their domain only as priced copies, and kept alive by Convoy's import records (full rules in [ADR 0033](0033-a-resident-artifact-is-held-in-a-domain-and-written-out-before-it-goes.md)).
- **L38.7** (US-38) a response cache in front of a serving unit keys on the weights, the server and the sampling parameters, and does not cache sampled answers by default (full rule in [ADR 0034](0034-a-serving-unit-loads-pinned-weights-answers-before-it-is-routed-and-is-metered-per-caller.md)).
- **L39.3, L39.7, L39.16** (US-39) a checkpoint is shards by content id committed by a manifest written last, restored only when every shard verifies, with unchanged shards referenced (full rules in [ADR 0035](0035-a-checkpoint-is-committed-by-its-manifest-and-restored-only-when-it-verifies.md)).
- **L41.7** (US-41) a suspended request records the content ids of the artifacts it read and reads newer versions again before it writes (full rule in [ADR 0037](0037-a-request-that-waits-is-held-by-the-controller-and-resumes-as-it-began.md)).
