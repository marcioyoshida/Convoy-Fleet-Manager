# Roadmap

Build order follows the dependency chain the design uncovered: nothing above depends on anything below it.

| Milestone | Deliverable | Unblocks | Exit criterion |
|---|---|---|---|
| **M0 Design** (this repository; closed 2026-12-14) | README, pipeline compiler, debate review, command map, ADRs, stories, walkthroughs, user-story probes (`docs/user-stories/`) | everything | the three architecture-changing abstractions (session, identity, networking) have ADRs; the ten structural misroutes in `docs/user-stories/README.md` are each settled by an ADR decision or amendment. **Met 2026-12-14:** session, identity and networking are ADRs 0020, 0016 and 0019; all fifteen structural misroutes (the ten first counted and five found later) are settled by the ADRs named in that table; all 37 ADRs were accepted on 2026-12-13. The mount namespace and fileserver ADR, which no milestone before M5 needs, moved to M5 |
| **M1 Toolbox** (closed 2026-12-15) | image with a real init, coreutils pinned to `LC_ALL=C`, `convoy-get`/`convoy-put`/`convoy-get-all` with hashing and metering, merge programs (`sum-by-key`), the annotation database with ≥ 60 entries (PaSh coverage) | pipes, signals, cost, audit | a partitioned `grep \| sort \| uniq -c` over 64 local files produces byte-identical output to GNU coreutils. **Met 2026-12-15, M1 closed:** the exit test (`toolbox/test/m1-exit.sh`) passes inside the image on every CI run. Started 2026-12-14 with the helpers, `sum-by-key` and the exit test; the annotation database reached 67 commands the same day, its stateless claims tested by the exit test and its shape by CI; the `sum` and `offset-renumber` merges and inlining small outputs into the artifact's ref followed on 2026-12-15. Not covered, and not asked of M1: the image is built in CI but not published to a registry, and no test yet shows `tini` forwarding a signal to the process |
| **M2 Session** | `run -it` terminals with job control, attach grants and end warnings in the terminal (ADR 0030), `write` and `wall` to the session journal of a user with no terminal attached (ADR 0027), the lend channel of the attach protocol with sparse lends of one root and snapshots current only when complete, and the client-side filter and scrub (ADR 0022), session pod restored from its journal, the attach protocol with token refresh and a shell per terminal, the controller as receipt writer, the `PS1` escapes (ADR 0020), the node health agent session with its verdict schema, action set and shadow mode (ADR 0021), the approval object with its `Approval` resource and the CEL two-person admission policy (ADR 0017), the `convoy.io/` label set and its three CEL admission policies (ADR 0018), WebSocket attach, parser (reuse mvdan/sh), planner with the local backend only, `explain` in the full form of ADR 0013 decision 3 and `type`, type-directed completion from the annotation database and the verb tables (ADR 0014, no model), audit stream, receipts, cost sources incl. package-metered spend under `/sys/cost` (gap G8) | every later verb | `explain` prints a plan with classes, partitions and a cost band for any POSIX pipeline; `history` works across two sessions |
| **M3 Distributed backend** | suspended requests in the controller's journal and the 202 answer with a status path (ADR 0037), request objects, the request-context header and its propagation by the toolbox (ADR 0036), the toolbox's checkpoint location, `checkpoint:` format annotations and resharding checks (ADR 0035), serving units compiled from `serve:`, multi-accelerator replicas as gangs and their placement across computers (ADR 0034), importer placement bound to a resident artifact's domain, imports within a claim and RDMA copies between domains (ADR 0033), the `streamed` input mode, its rate in placement and its partitioning across the process tree (ADR 0032), edge placement with contact age and power, link-class selection and the architecture check (ADR 0031), interactive placement by the smallest share near the data, and the start estimate with `--wait` (ADR 0030), reading in place or staging per input, the file-system capacity check and stage-in and stage-out steps in the plan (ADR 0029), placement by memory domain, domain capacity in `explain`, and memory and spill sizing for Spark and dataframe stages (ADR 0028), the image as a placement input with pulls from the nearest replica (ADR 0026), placement over every mounted computer by the ordered filter, partitions sized to `max_duration`, and `--on` (ADR 0025), `image-build` over rootless BuildKit with the pool's platforms and a `provenance: session` attestation (ADR 0022), Indexed Job map+merge, JobSet for coordinated groups (gap G5), completion contract incl. `--gang` (ADR 0004 amendment 1), `podFailurePolicy`, requests per class, do-not-disrupt, quota pre-check, `wait`, `time`, `timeout`, `ulimit` | batch wedge | the 412 GiB example in `pipeline-compiler.md` runs on a real cluster with a 95 % floor and a receipt; an 8-replica `--gang` job restarts all replicas from its checkpoint when one is preempted |
| **M4 Caching and Argo** | inputs read again before writes and idempotency kept across resumes (ADR 0037), idempotency keys for writing tools and agents' cached answers scoped by user (ADR 0036), checkpoint shards by content id, manifests written last and unchanged shards referenced (ADR 0035), weight caches by content id on each node and response-cache keys by weights and sampling (ADR 0034), the resident tier of the artifact index, write-out by content id and rematerialization (ADR 0033), stream manifests from inventories, window entries by content id, stream positions in checkpoints and packed forms (ADR 0032), `done-local` and `delivered` for outputs on edge devices, and images moved by changed layers (ADR 0031), staged copies as cache entries by content id, verified before use, from pinned sources (ADR 0029), raise and delivery times of events in receipts (ADR 0027), pins on digests named by receipts, holds and running units (ADR 0026), settlement in each computer's price model, allocations with their balance (ADR 0025), stderr as one path across the pod's life, with the log device named in the receipt (ADR 0023), content-addressed artifact store with retention classes, holds and `replay --verify` (gap G9), a reverse lineage index for `secret scrub` (ADR 0007 amendment 5), no-cache for `deterministic: false` (gap G7), cache hits, limit pushdown, top-K rewrite, merge trees, Argo backend for `for`, `tee >(…)`, `wait` as the DAG join (gap G1), conditionals | ML pipelines | a rerun with one changed input re-executes only the affected partitions; the diamond in `walkthroughs.md` §1 compiles to one Workflow |
| **M5 Mounts** | first, the mount namespace and fileserver ADR, moved here from M0 on 2026-12-14 (how session mounts behave on object stores with no append and no atomic rename, on RWO volumes attached to one node, and on RWX volumes whose writes are not atomic, written against ADRs 0011, 0029 and 0032); checkpoint tiers, drains to the durable store and restores from the nearest verified copy (ADR 0035), stream window devices, read pins on manifests and archive restores (ADR 0032), the `fs` field in `/sys/compute/<id>/fs/`, linked-file states in `ls` and `du`, and `mv` across devices that deletes only after verifying (ADR 0029), the `/dev/shm` drivers with volatile semantics and declared backing (ADR 0028), the `/dev/notify` channel drivers and `/sys/notify/` with state, residency and price (ADR 0027), the `/dev/registry` driver with repositories, digests, tags as links and referrers, `cp` with referrers, `du` of shared layers (ADR 0026), the `/dev/iac` state device with drift (ADR 0024), the `/dev/metrics`, `/dev/logs` and `/dev/traces` drivers with bounded selector reads, the settle rule and query pricing (ADR 0023), the `worktree` source device with snapshots keyed by the git tree hash and `worktree_retention` (ADR 0022), mount namespace (`/pvc`, `/s3`, `/home`, `/scratch`, `/tmp`, `/artifacts`, `/queues`), session fileserver with per-type drivers reported by `caps`, `ls`/`cp`/`du`/`df` with cost, `umount` vs `rmvol`, snapshots, `fuser`, queue devices with bounded topic reads and schema-registry decode, encode and pinned reader schemas (ADR 0012 decision 10), `mkfifo` on a broker and `seek` (ADR 0012), table devices with snapshot-pinned reads, one-commit writes, `stat` on a table and `--at` (ADR 0015) | storage stories, edge buffering | `rmvol` refuses while in use and snapshots first; `df` lists every orphaned claim with its monthly cost; `cat` on a topic plans one partition per topic partition with an exact input size |
| **M6 Queueing and priority** | wait deadlines, inherited by a waiting request's children, and waits on child processes (ADR 0037), request budgets, depth, cycles and cancellation of a request's calls (ADR 0036), checkpoint retention by `--checkpoint-keep` and pins for readers (ADR 0035), preemption by a serving unit's `serve:` priority, the gateway's cold-start queue and load shedding by caller priority (ADR 0034), the `holding` state, its approval beyond `resident_hold_max` and write-out at a preemption notice (ADR 0033), interactive priority within `interactive_quota`, and release on idle or detach (ADR 0030), domain claims, holds past `domain_hold_max` with approval, `domain_reserve`, and gang restarts into another healthy domain (ADR 0028), `batch` through Kueue, `nice`/`renice`, preemption as stop-with-checkpoint, grace from `checkpoint_seconds` | multi-tenant batch | an interactive pod preempting a training job never burns its floor and the job resumes from its checkpoint |
| **M7 Identity and secrets** | classes with a retention and a handling, set by mounts and inherited by outputs, and holds past a class's retention up to its `hold_max` (ADR 0006 amendment 3, consistency pass C6 and C13), delegations re-exchanged on resume and approvals inside requests (ADR 0037), request-scoped credentials carrying the user, residency of model endpoints and traces, and conversation memory (ADR 0036), group, class and residency of checkpoints and grants to their readers (ADR 0035), caller token budgets, cache partitioning by calling group, the offloaded cache's class and release gates for callers (ADR 0034), import grants, class and residency on resident artifacts and the scrub tied to them (ADR 0033), stream credentials kept by the controller and approval for reading another group's store above `stream_share` (ADR 0032), edge device certificates that outlast `contact_max`, revocation at contact and trust roots delivered ahead (ADR 0031), gateway login for interactive applications and launches from inside as the attached person (ADR 0030), per-group staging directories on computers without isolation and no staging of `class=restricted` data to them (ADR 0029), routes per group in `/etc/notify.d/` and answers only from channels with mapped, re-authenticated accounts (ADR 0027), repository ownership by group, pulls scoped to the pod's group, trusted signers per profile and vulnerability exceptions with expiry (ADR 0026), the per-kind credential exchange and `identity=per-user\|per-group\|shared` (ADR 0025), approvals pinned to plan hashes and the runner identity per module path (ADR 0024), telemetry tenancy, `label-enforce`, `telemetry_readers` and residency per device (ADR 0023), provenance levels `ci`, `session`, `any` per profile (ADR 0022), ADR 0016 (user and groups from the login token, group-owned objects, `svc:<group>` for unattended work, `wheel` assumes root with approval, `/etc/fstab.d/<group>`), `whoami`, `id`, owner labels + CEL admission, the group boundary as default-deny in the namespace template (ADR 0019), `sudo`, secrets as references, reference-only RBAC, workload identity, secret versions + reference index + `fuser` + `secret rotate`/`retire` + `kill -HUP` reload (gap G10) | multi-tenant safety | a user cannot `kill` a process owned by a group they are not in, or read a secret they can mount; a member can act on an absent colleague's job |
| **M8 Fleet** | waiting requests in `ps`, their price and their events (ADR 0037), request trees, counted fallbacks and the distribution of request cost (ADR 0036), failed-commit events, the age of the last commit and the share of time stalled on checkpoints (ADR 0035), readiness by answer and replicas taken out of the route when a member fails (ADR 0034), lost parts of resident artifacts and the domain's `resident/` listing (ADR 0033), stream completeness counting, `starved` and relay failover (ADR 0032), the contact model with late-contact alerts, fan-outs over fleet views, `replace` and workloads outside Convoy (ADR 0031), drain and preemption notices to attached people, and allocation use outside Convoy (ADR 0030), removal of staged copies and per-process file systems after `stage_keep`, and idle file systems shown with their price (ADR 0029), domains that drain before reuse, device-memory scrub between groups, and the `fabric` class with the domain scope (ADR 0028), the notifier in the controller per residency with the closed event set, roll-up per process tree, the fallback route, daily test events and site spools (ADR 0027), `fuser` on a digest, mirror presence before a release and the inventory's check of lifecycle policies against pins (ADR 0026), the `/dev/compute/` class with `by-kind` views, `/sys/compute/<id>/` with `queue`, `/sys/proc/<pid>/backend` and `unknown` on an unreachable computer (ADR 0025), `mknod` with the runner's plan as `explain`, registration from module outputs, `/sys/<class>/<id>/iac/` and adoption by `import` blocks (ADR 0024), `top`, `ps` and `netstat` columns from the default telemetry devices, `?` with an age when unknown (ADR 0023), session hosts per residency, including edge sites (ADR 0020), device tree `/dev/k8s/by-id` + views, `/sys/k8s` metadata, hotplug events, the node tree under `/sys/k8s/<id>/nodes/` with `online` and `fenced` (ADR 0011 amendment 5), per-component `online` files, the `degraded` states and their exclusion from allocatable (ADR 0021), `mount` of clusters under `/clusters/…` with identity options, read-only `all` union, disconnected mode, cross-cluster artifact boundary with egress in the band (ADR 0011) | multi-cluster | `ps -A` across three clusters; a cross-cluster stage shows its egress cost at dry-run; a removed cluster fails `ls` fast instead of hanging |
| **M9 Packages** | inference server and autoscaler packages with `cache-salt` and load metrics in `caps` (ADR 0034), publish and import shims in the toolbox for dataframe, tensor and actor frameworks (ADR 0033), reader-library shims in the toolbox and object-store inventory drivers (ADR 0032), fleet manager drivers and Convoy's own edge agent (ADR 0031), the notebook hub driver and the Slurm and VM interactive shapes (ADR 0030), per-kind staging in the compute drivers and the transfer-service drivers (ADR 0029), the DRA driver mapping for domain claims and the modules for in-memory caches, stores and shuffle services (ADR 0028), channel driver packages and modules for chat, mail, incident tools and webhooks (ADR 0027), registry driver packages and modules for registries, caches and mirrors (ADR 0026), compute driver packages for `slurm`, `fn`, `batch` and `vm` under one contract (ADR 0025), device packages with a contract and Terraform modules per provider (ADR 0024), `pkg` (GitOps-reconciled user packages), `tool add` (toolbox layers with annotations), package manifest with `requires` against `caps` | platform adoption | installing a package with a missing requirement fails at pre-flight with the platform's instruction |
| **M10 Signals node agent** | receipt spools, clock offsets and power budgets on edge devices (ADR 0031), the fabric burn-in probe on each domain (ADR 0028), preemption grace bounded by each pool's `preemption_notice` (ADR 0008, L27.13), cgroup freeze DaemonSet for STOP/CONT; group freeze with a Lease barrier (ADR 0008 amendment 1, gap G2); node health collectors (hung tasks, EDAC, GPU events) and the receipt spool (ADR 0011 amendment 5, ADR 0009 amendment 1); the probe package for GPU, shared-filesystem, memory and disk faults, peer attribution and the `convoy.io/untested` burn-in taint (ADR 0021); `pause`/`resume` as a framework checkpoint and a release (ADR 0008, consistency pass A8) | interactive control | `kill -STOP --group` on a 64-GPU job freezes all ranks within one tick and `kill -CONT --group` resumes them; STOP on one rank is refused |
| **M11 Networking and services** | resuming under the first release and state migrations (ADR 0037), agent routing in the release and model versions pinned per conversation (ADR 0036), metering per caller at the gateway, the range form of `scale` and capacity-keeping reloads (ADR 0034), gateway paths per interactive process (ADR 0030), `wait --slo` and `release --canary` on named unit conditions evaluated on the canary's series (ADR 0023), dev units named `<name>-<user>` with `--from`, `--like`, `--follow` and `--debug`, `attach --env-of` (ADR 0022), `expose` with reach, span and grants, `run --connect`, `netstat` and `/sys/unit/<name>/net/`, the session hosts view and `attach -L` (ADR 0019), default-deny policy, Gateway routes, service units with probes and rollouts, `release` that writes intent to the GitOps repository and waits for reconciliation (gap G3), `scale` delegating stateful scale-down to the operator or refusing (gap G6) | `run api-server` | a process exposed publicly has a certificate, a route, and a rollback in under a minute; a `release` to prod without a second approver exits 3 before any write |

Not scheduled: debugging (ephemeral containers), devices (DRA claims), events and triggers, time (`at`), locks, named pipes, backups and environment forks. They are designed in `docs/stories.md` and will be slotted once M3 ships.

## Non-goals, permanently

Translating text tools into engine operators. Deciding from output size. Streams as the default pipe. Auto-upgrading a pipeline to a cluster engine because the input looks big. Emulating `fork`, `ptrace`, shared memory or real-time scheduling across pods.

## Rules bound to milestones · 2026-11-09

From the user-story probes. Each milestone's exit criteria include the rules listed under it.

**M1**

- **L4.2** the toolbox provides `convoy-metric key=value` writing to `/sys/receipt/$pid/metrics`; receipts carry a `metrics` map flagged self-reported (see US-07 L7.2).

**M2**

- **L21.3** the generated kubeconfig uses an exec credential to the session; no token in the file.
- **L21.6** bounded in-memory scrollback per terminal; a resume says what was dropped or lost in a restore.
- **L21.7** prompt marks carry the age of cached state; stale marks render `?`.
- **L21.8** dormancy stops local commands and resumes them at the next attach; ended `session-dormant` after `session_idle`.
- **L21.10** a local command past `local_max` warns once and is receipted `over local_max`.
- **L18.3** an approval object is `void` only for an enumerated reason (policy edited, hold lost, device removed, group cannot answer); re-created and re-paged; re-priced at resume.
- **L18.4** identical pending requests (same shape, same group) share one approval object with a waiter count; one answer resumes all; inputs held once.
- **L18.5** answers on an approval object are visible to the requesting actor regardless of L17.6.
- **L18.6** every approval policy has a bounded timeout (24 h default); expiry releases holds, pages and exits 3; `df` lists held bytes per pending object.
- **L19.1** `cost --by group` prints declared and settled per group with the allocating component, an idle share, a `?` row, `declared only` where no cost package maps the label, and `unverified` on shell-only clusters.
- **L19.2** ownership walks ownerReferences to the nearest labelled ancestor (`child of <ancestor>`); the controller labels children templates cannot reach; packages declare propagation in `caps`.
- **L7.2** metered entries are labelled `declared`; a later `settled` source (provider billing export) reconciles; FinOps sees both; a package whose declared spend is under settled by a platform threshold is flagged in `pkg list`.
- **L23.5** the health model is sent only the kernel facilities the policy names, never an audit record.
- **L23.10** the node health policy and probes run in each site's part of the controller; ambiguous verdicts queue for the link.
- **L23.11** infrastructure retries are counted apart from `--retries`, within `infra_retries`.
- **L25.2** `lend --dry-run` lists sent, excluded and withheld files; a build that needs one is refused.
- **L25.3** data files are refused by `lend_exclude`, naming the session's residency.
- **L31.3** `write` to a detached user is journaled; notify verbs exit on acceptance.
- **L34.4** `^Z` in an interactive terminal says the allocation still counts.
- **L34.11** a second person attaches only by the owner's grant.
- **L34.15** every end of an interactive process is warned.
- **L42.2** a launch from inside an interactive process names the person whose input ran it.
- **L42.3** `nohup` in an interactive terminal is a launch from inside.
- **L42.4** a warned interactive end takes a final checkpoint.

**M3**

- **L5.1** `--gang` requires `--checkpoint` on a zone-independent device (object store or RWX); the planner refuses a per-replica PVC path for checkpoints; `explain` prints the rule.
- **L5.6** the session pre-creates PVCs named `<pid>-<index>` and mounts them by index through the downward API; they are retained on restart and on `kill` (ADR 0006); M3 exit criterion gains this case.
- **L24.5** a source-repository mount's `image=` (or its devcontainer) runs local stages under it in that image; `explain` names every stage's image.
- **L25.9** `image-build` steps run without registry credentials and with `build_egress`; the builder pushes.
- **L25.13** local stages under a worktree get a discarded writable overlay.
- **L27.6** cross-provider copies above `transfer_min` use the provider's transfer service, verified.
- **L29.8** a computer's log sink counts for residency.
- **L29.10** the remaining deadline compiles into an external scheduler's time limit.
- **L29.12** throttled and dropped function invocations count as failures.
- **L29.15** account-wide limits are checked net of what others hold.
- **L29.18** a stage over several topologies is split per topology.
- **L32.2** a gang with `--domain` is never split; the domain each member got is recorded.
- **L32.3** a domain's capacity is its healthy free size; `explain` refuses when none fits.
- **L32.16** `explain` sizes memory and spill for Spark and dataframe stages.
- **L32.17** no memory is shared across computers.
- **L33.4** staging is priced in the stage's band.
- **L33.5** a stage succeeds only when its outputs are verified at their destination.
- **L33.14** placement drops computers whose file systems cannot hold the stage.
- **L33.15** read in place unless staging is cheaper or faster; `explain` says why.
- **L33.16** `explain` warns on file counts above a metadata limit.
- **L34.9** interactive requests print a start estimate; `--wait` bounds it.
- **L34.14** interactive work gets the smallest share outside domain pools.
- **L35.6** edge transfers use the link class allowed; images by changed layers.
- **L35.14** power budgets gate edge stages.
- **L35.16** image architectures checked before any transfer.
- **L36.3** a pipe above `stage_max` is refused with the `|=` spelling.
- **L36.13** a stream is partitioned across its process tree.
- **L36.14** placement checks a stream's needed rate.
- **L37.9** an importer is placed in its resident artifact's domain, or reads the stored form.
- **L37.14** importers in other domains read RDMA copies.
- **L38.9** serving replicas spill to other computers in the residency.
- **L38.15** a multi-accelerator replica is a gang that leaves the route when a member fails.
- **L39.10** the toolbox passes the checkpoint location; formats are annotated.
- **L39.14** restarts at another size need a format that reshards.
- **L40.13** calls made for a request carry its remaining contract.
- **L40.14** requests have ids on every call and a tree of calls.
- **L41.3** a request that waits is suspended and answers 202 with a status path.
- **L41.9** suspended requests are journaled by the controller and resume on any replica.

**M4**

- **L1.6** `crontab` derives `startingDeadlineSeconds` from `--deadline`, and a skipped run writes a receipt with exit 2 and the declared action.
- **L26.3** telemetry receipts record source and resolution; `replay --verify` fails across downsampling.
- **L26.6** artifacts from telemetry reads keep the source's retention and its scrub.
- **L27.9** decommission refused while holds; `hold move` keeps expiry and chain of custody.
- **L27.10** receipts and holds naming a broker's offsets are listed and copied before it goes.
- **L29.4** a scheduler's requeue is a new attempt with its stderr kept.
- **L29.6** receipts settle in each computer's price model.
- **L29.11** image conversions start from the digest and are cached by it.
- **L30.3** pinned digests cannot be deleted; `du` splits shared layers.
- **L30.15** receipts record every container that ran, injected ones included.
- **L31.6** messages are rolled up, rate limited and priced to the owning group.
- **L31.10** events at a disconnected site are spooled with receipts.
- **L33.2** staged copies are cache entries verified before use.
- **L33.9** transfers resume per file; a stage starts on a verified manifest.
- **L33.18** a stage-in reads a pinned snapshot of its source.
- **L34.7** inputs read by a kernel are recorded with snapshots.
- **L34.18** interactive output is marked and not released until reproduced.
- **L35.3** `done-local` until outputs are delivered; the only copy is stated.
- **L35.4** edge uploads stay within residency, with the device's location.
- **L36.4** a stream's position is in every checkpoint.
- **L36.6** a stream's requests are priced; a packed form is offered.
- **L36.7** window entries are keyed by manifest content ids.
- **L36.18** large manifests come from inventories.
- **L36.19** a stream's seed and partitions are pinned.
- **L37.2** resident artifacts are registered in the artifact index.
- **L37.3** reads from outside a domain are priced copies.
- **L37.6** holding is priced and compared with staging.
- **L37.7** resident artifacts are immutable.
- **L37.13** import records, not framework references, keep resident artifacts alive.
- **L38.4** cached weights are per-node cache entries by content id.
- **L38.7** response-cache keys include weights, server and sampling.
- **L38.10** weights are pinned by content id or digest.
- **L39.3** a checkpoint commits by its manifest written last.
- **L39.7** a restore verifies every shard against the manifest.
- **L39.16** unchanged shards are referenced, not rewritten.
- **L40.7** agents' cached answers are scoped by user.
- **L40.16** writing tools get idempotency keys per request step.
- **L41.2** a request's timers are held by the controller, never as managed objects.
- **L41.7** inputs are read again before a resumed request writes.
- **L41.15** a wait resumes once; idempotency keys survive resumes.
- **L42.5** `latest` enters the reader's artifact id as a step.
- **L42.7** runs of unreleased notebook files are not promoted.

**M5**

- **L4.1** object-store mounts record the source artifact id as object metadata on `cp`; `ls -l` shows it; `run --model=` resolves and pins the id in the unit receipt; when the registry is the artifact store itself, `ln -s` is the recommended spelling.
- **L4.5** the fileserver resolves every path argument to a content id at plan time, by sha256 for small objects and by object version id plus size for large ones, and the receipt says which.
- **L6.4** `backup` excludes Secret objects by default; `--include-secrets` is audited; the receipt lists exclusions.
- **L22.3** the schema cache is keyed by registry and id with fingerprints; a mismatch is refused naming both registries.
- **L22.7** fixed text forms for timestamps, decimals, bytes, enums and unions, named in the column list.
- **L25.10** the worktree device id carries the user; snapshots are the lender's unless shared.
- **L26.7** an unestimable telemetry read is bounded by its upper bound.
- **L26.8** telemetry estimates use statistics endpoints only.
- **L26.10** a read across telemetry stores names those it missed and is degraded.
- **L27.3** account resources in no Terraform state are listed before translation.
- **L27.5** a table copy rewrites its metadata; byte copies of tables are refused.
- **L28.4** claimed `caps` are verified against the provider before registration.
- **L30.2** tags owned by GitOps, CI or replication are moved as intent.
- **L30.9** image copies carry their referrers.
- **L30.14** registries carry residency; copies never leave it.
- **L31.13** messages carry no output; channels carry residency.
- **L32.9** `/dev/shm` files are written once; no writable shared mapping across nodes.
- **L32.10** `/dev/shm` devices are volatile with declared backing; a lost object is `EIO`.
- **L32.14** spill to a bounded device; shuffle files owned per process and removed.
- **L33.6** `mv` across devices deletes only after verifying.
- **L33.10** a stage-out ships only files the process wrote.
- **L33.19** linked files show their load state in `ls -l` and `du`.
- **L36.2** archived objects are restored before a stream; a read pin holds the manifest.
- **L36.10** reader caches go to the window device.
- **L36.12** windows are encrypted for restricted data and removed at the end.
- **L39.4** uncommitted shards end with their attempt.
- **L39.9** checkpoints write to the fastest tier and drain to the durable store.
- **L39.15** restore time is estimated and read from the nearest verified copy.
- **L42.6** a reader of `latest` pins one checkpoint at a time.
- **L42.13** a checkpoint's only copy at sea is kept until drained.

**M6**

- **L5.5** the deadline counts from submission by default, queue and pause time included; `--deadline-from=start` opts out; `explain` prints the choice and the queue estimate.
- **L32.5** `domain_reserve` keeps domain pools for claims; stranded members priced to the platform.
- **L32.13** whole-domain holds past `domain_hold_max` need approval.
- **L32.15** `--domain` and `--gang` are not inherited.
- **L34.2** interactive idle is measured on held resources.
- **L34.17** interactive executables are refused under `batch`.
- **L37.4** a holder with importers is `holding` until release, then writes out.
- **L37.11** holding beyond `resident_hold_max` needs approval.
- **L37.16** a preemption notice writes out what fits.
- **L38.14** cold starts are estimated; requests queue to `serve_queue_max`.
- **L38.16** serving preempts batch only at its `serve:` priority.
- **L39.2** retention is `--checkpoint-keep` in the contract.
- **L39.11** readers pin checkpoints; promotion keeps them.
- **L39.13** `--checkpoint` is not inherited.
- **L40.3** cancelling a request cancels its calls.
- **L40.6** requests have a budget summed across models.
- **L40.15** request depth is bounded and cycles refused.
- **L41.4** suspended requests end at a declared wait deadline.
- **L41.8** any outcome of a wait resumes the request.
- **L41.13** children of a suspended request inherit its wait deadline, still capped by a Convoy caller's remaining time and budget (consistency pass A5).
- **L42.15** a wait may not outlast its delegation.
- **L42.19** a request's children at sea are cancelled at contact and billed to it.

**M7**

- **L21.5** `newgrp` to a group of another residency is refused, naming `attach --residency`.
- **L21.9** no exec, attach, port-forward or ephemeral container on session pods; break-glass by approved `sudo`, shown by `who`.
- **L6.6** `ls -l` under a cluster mount shows `?` as owner for unlabelled namespaces; `chown` adopts them; the inventory counts them as unmanaged.
- **L7.6** `egress:` with hostnames requires `caps: fqdn-policy`; without it the planner refuses or routes through the platform's egress proxy package; `explain` names the mechanism.
- **L17.3** an approval policy may name a fallback group; the refusal prints both; `--approver=<fallback>` is receipted with the primary group's size; root never approves.
- **L17.4** a refused write to a root file names the user the redirect ran as and the `sudo tee` spelling.
- **L17.6** the owner column of `ps`, `top` and `ls -l` is the group; the actor is visible to members and root only.
- **L17.7** `cron list` marks entries whose actor was removed at the provider; they keep running as the group's service identity.
- **L17.8** `secret set` records its source (`prompt`, `stdin`, `producer`); `secret list --actor` marks what a user knows.
- **L9.4** `secret retire` is two-phase: disable (version kept, reads denied and logged) for a cooling period, then delete; `fuser --unknown` lists Secret objects referenced by any pod path (env, envFrom, volumes, CSI) that the index did not create; denied reads reopen the retirement.
- **L22.2** each device class reports its `scrub:` capability; matches it cannot remove are reported with their removal date.
- **L22.4** consumer groups past matched offsets are listed with owners and paged.
- **L22.5** `--purge` needs an approver from each purged object's owning group.
- **L22.6** scrub match locations are readable by security and the owning groups only.
- **L22.8** schema-aware scans of string fields; `--budget` binds in order of exposure, unscanned ranges listed.
- **L24.9** provenance is a mount requirement checked at plan time; secret-shaped files in image layers are refused everywhere.
- **L26.14** telemetry reads pass the redactor before terminal, journal and artifacts.
- **L27.2** Terraform state and plans are a secret sink.
- **L27.11** `secret move` rotates on the target; values copied only controller-side.
- **L28.3** a re-plan voids the approval and re-asks with the diff.
- **L28.7** delegated paths take package instances only; principals limited to the group.
- **L28.11** where the runner publishes plans is declared; sensitive inputs are references.
- **L29.5** computers declare per-user, per-group or shared identity.
- **L30.5** repositories belong to groups; pulls are as the pod's group.
- **L30.8** stale scans are rescanned or refused.
- **L30.10** each computer reports whether it enforces signatures.
- **L30.13** vulnerability exceptions are approvals with an expiry.
- **L31.4** events go to groups, never only to a person.
- **L31.12** approval requests go to the approving group's on-call.
- **L33.8** staging into per-group directories only on computers without isolation.
- **L33.12** staging into a shared quota past `stage_share_max` needs approval.
- **L34.5** interactive applications only through the gateway login.
- **L34.6** restricted notebooks are scrubbed when they leave the home device.
- **L34.12** launches from a kernel are the attached person's.
- **L35.5** device certificates outlast `contact_max`; revocation at contact.
- **L35.17** trust roots reach devices before images that need them.
- **L36.5** stream credentials are refreshed by the controller.
- **L36.11** streams above `stream_share` of another group's device need approval.
- **L37.5** imports need the holder's tree or a grant in its group.
- **L37.12** resident artifacts carry class and residency; the scrub is tied to them.
- **L38.5** prefix caches are partitioned by calling group.
- **L38.11** weight changes notify callers and wait for their gates.
- **L38.12** offloaded key-value caches carry their callers' class.
- **L38.13** calls to serving units count in the caller's budget.
- **L39.5** checkpoints belong to the run's group and carry its class.
- **L39.12** checkpoint copies stay in their residency.
- **L40.4** conversation memory carries its data's class and retention.
- **L40.5** tool calls act as the request's user within the agent's rights.
- **L40.9** model endpoints carry residency; no failover outside it.
- **L40.10** model calls go only through devices or the gateway.
- **L40.12** request traces stay in their data's residency.
- **L41.5** a waiting request holds a delegation re-exchanged under current rights.
- **L41.10** approvals inside requests are ADR 0017 objects.
- **L41.11** an approver is independent of the request's user and inputs.
- **L41.12** waiting state keeps its class and retention.
- **L42.11** an edge computer's residency is its contract's; delivery held on location.
- **L42.14** a removed edge computer's only copies are drained, then wiped past retention.
- **L42.17** an outside event resumes only from the sender its wait names.

**M8**

- **L21.1** session pods: PDB, do-not-disrupt while local work runs, no spot; every eviction is a drain with notice and restore.
- **L20.3** a withdrawn hostname stays reserved to its group for a hold period (30 days default); `netstat --held` lists held names.
- **L19.4** on an `admission: shell-only` cluster `explain` prints the mode, cost and holds are `unverified`, `backup` and `cost` selectors need `--include-unverified`, `chown` is root-only; the inventory lists the cluster as an accepted risk.
- **L10.9** `caps` is evaluated per target device at plan time; a backend the site lacks is a plan-time refusal naming the capability and the site.
- **L23.7** `caps: node-repair` says whether the repairer honours a drain; where not, the controller drains within its wait.
- **L23.8** burn-in capacity is listed as joining, with the estimated start in `status` and `wait`.
- **L24.2** the plan checks the digest's platforms against the target pool's.
- **L24.7** `explain` prints the namespace's defaulted limits, quota headroom and Pod Security level with their sources.
- **L26.11** `caps: label-keys`; joins fall back to pod names.
- **L26.15** live columns from one controller cache per store, cost shared.
- **L27.14** the release diff covers the clusters' `caps` and the verbs they disable.
- **L27.15** script bands include units over a horizon; `cost --reprice-at`.
- **L28.2** `mknod` shows its stage; `kill` closes the PR before apply, defers during it.
- **L28.5** destroys of data resources a change did not name are refused; a workspace per instance.
- **L28.6** a partial apply registers `iac: partial`, priced and completable.
- **L28.9** an unreachable runner is reported; out-of-band devices marked for adoption.
- **L28.10** adoption needs a no-change plan.
- **L29.9** `release` and `scale` on a module-installed VM pool write intent.
- **L29.13** processes on an unreachable computer are `unknown`, with the backend job id.
- **L29.14** node verbs on an externally operated computer become requests.
- **L30.4** lifecycle policies never expire a pinned digest.
- **L30.11** a release checks the target's mirror first.
- **L30.12** `fuser` on a digest lists every pod running it.
- **L31.2** routes never edit schedules, escalations or alert rules.
- **L31.7** messages are updated or superseded as the object changes.
- **L31.8** a failed delivery is an event to the fallback route.
- **L31.11** events carry a deduplication key from the object path.
- **L31.14** `--notify` covers the process tree; children roll up.
- **L31.15** every event class has an urgency.
- **L31.17** expiring objects warn their owning group.
- **L32.7** a domain drains before reuse.
- **L32.8** device memory is cleared between groups; `mem_scrub=` declared.
- **L33.3** staged copies keep their residency and are removed at the end.
- **L33.7** staged copies and per-process file systems removed after `stage_keep`.
- **L34.8** drains and OOM kills are told to the people attached.
- **L34.10** allocation use outside Convoy shown in `cost`.
- **L35.2** fan-outs over contacts report each device's state.
- **L35.8** `replace` carries work, not data; silent work becomes `lost`.
- **L35.10** workloads outside Convoy are read at contact and counted.
- **L35.12** a local stop on a device wins.
- **L35.13** edge children count deadlines in contacts.
- **L36.8** shards read and skipped are counted against the floor.
- **L36.9** streams use every declared relay and fail over.
- **L37.8** a lost part of a resident artifact is `EIO` under the floor.
- **L38.8** a replica is routed only after it answers.
- **L39.6** checkpoint stalls and storage are priced.
- **L39.8** failed commits are events; the last commit's age degrades a run.
- **L40.8** fallback answers are declared, recorded and degraded.
- **L41.6** waiting holds no replica and is priced as storage.
- **L41.16** a wait on a platform group raises bounded events.
- **L42.10** components replaced on a device are `drifted`.
- **L42.16** a lost device under a waiting request is reported.
- **L42.18** a fan-out's end withdraws what it never delivered.

**M9**

- **L20.4** `--internal` certificates only from an issuer `caps` lists as private; otherwise refused unless `internal-ct: allowed`.
- **L8.6** holds copy the image by digest into a platform-held registry device (`/dev/registry/by-kind/held/<id>`, one per residency), or refuse when none exists.
- **L24.8** branch units carry the profile's `branch_unit_ttl` and show their daily cost.
- **L28.8** usage-priced bands from contract inputs; plans reused per input hash.
- **L28.13** package upgrades never re-plan instances.
- **L30.17** production takes public images only from a platform mirror.
- **L32.11** stores inside a process count in its bound; installed stores are devices.
- **L32.12** domain layout is read from the driver, never written.
- **L33.11** lasting file systems from modules, per-process ones from drivers.
- **L34.13** a platform notebook hub is the driver; no second spawner.
- **L35.11** intent merged into the fleet manager's deployment.
- **L37.10** framework GPU objects count in the process's bound.
- **L37.15** layouts are declared and checked at import.

**M10**

- **L23.4** a drain caused by a component the checkpoint needs skips the checkpoint.
- **L23.6** readings carry the collector version; a step that coincides with a rollout is the rollout's.
- **L23.9** at most one abandoned probe per component per node.
- **L29.2** signals a computer does not deliver are refused.
- **L35.7** signals to a device out of contact are queued.
- **L35.15** edge receipts carry the clock source and offset.
- **L42.8** one writer per fleet manager component.
- **L42.9** artifacts move to devices as missing shards.

**M11**

- **L20.1** `expose` and grants on a GitOps-managed unit are written as intent; the receipt carries the commit.
- **L20.5** `explain --connect` prints the path class and price per gigabyte; Services prefer the same zone.
- **L20.6** revoking a grant lists running callers, needs `--yes`, and notifies their group.
- **L20.7** `expose` pre-flights hostname and path against every route on the Gateway; foreign routes show owner `?`.
- **L20.9** `nohup` promotion re-plans reach as granted `--connect`, or refuses.
- **L20.10** `release` reports open long-lived connections on the old version and applies a drain window.
- **L19.3** adoption writes labels only; `scale` and `release` on an adopted object refuse naming `unit add <name> --from-live`, which writes the unit record and marks it `adopted`.
- **L3.5** `caps: metrics` is required for any metric condition; absence is a plan-time refusal, never a fallback (ADR 0023 decision 5 makes it a named condition on a metrics device).
- **L4.3** platform default `idle_timeout` per unit class with a GPU; idle is scale-to-zero with volumes retained (ADR 0006); `ps` shows IDLE and the receipt the idle cost.
- **L12.3** consumer units default to `maxSurge: 0`, the cooperative-sticky assignor and a drain on TERM that commits before leaving; printed by `explain`.
- **L24.6** `--connect=<path>@<range>` checks the target's version from `/sys`.
- **L24.10** undeclared egress is printed; units declare `--egress`; dropped connections counted per unit.
- **L25.5** a followed unit is digest and tree; a digest passes only for the tree it was built from.
- **L25.6** debugger pauses are shown and bounded by `debug_pause_max`.
- **L25.8** `--follow` coalesces builds, caps them per hour and shows their cost.
- **L25.12** dev units are refused in mounts with `release_path=git`.
- **L25.14** secret-shaped plain `--env` values are refused; `--env-of` writes none.
- **L25.15** `explain` of `--like` lists the target's policies it does not reproduce.
- **L26.13** `slo:` may name a platform SLO; shadowing is refused.
- **L26.16** unattended conditions read as `svc:<group>`; a long `unknown` rolls a canary back.
- **L27.7** replication packages provide lag; the cutover waits on it.
- **L27.8** rollback after moving writes needs reverse replication.
- **L27.17** a canary across providers writes DNS weights as intent.
- **L29.16** `expose` on a VM pool compiles to its firewall as module intent.
- **L38.2** the autoscaler alone owns a load-scaled unit's count.
- **L38.3** reloads keep ready capacity above load.
- **L38.6** tokens are metered per caller at the gateway.
- **L40.2** an agent's routing, prompts and tools are released.
- **L40.11** conversations pin their model versions.
- **L41.14** a request resumes under the release it began under.
