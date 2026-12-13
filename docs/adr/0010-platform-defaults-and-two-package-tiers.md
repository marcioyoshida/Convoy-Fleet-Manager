# ADR 0010: The platform team owns defaults; packages come in two tiers and two verbs

**Status:** Accepted · 2026-12-13, after the consistency pass (`docs/consistency-pass.md`) · proposed 2026-11-08 · amendment 1 revised 2026-11-12 with user-story finding L27.4 (marked inline) · revised 2026-12-12 by the consistency pass (`docs/consistency-pass.md`), marked inline · status word aligned to Draft 2026-12-13 (consistency pass M4)
**Supersedes / relates to:** docs/debate-review.md §9; docs/stories.md story 7

## Context

Golden paths (which CA, which backup target, whose pager) are org-specific. Operators and CRDs are cluster-scoped and need cluster-admin. Helm does not check dependencies against the cluster, and uninstall leaves claims behind. Adding a command to the toolbox is an image operation, not a Helm release.

## Decision

Platform packages (operators, controllers, CRDs) are installed by the platform team through GitOps and appear in `caps`. User packages are namespaced releases of pre-approved charts via `pkg install`, reconciled by Argo CD or Flux. `tool add` adds a command to the toolbox as an image layer and requires an annotation entry. Every package carries a manifest: provides, requires (checked against `caps`), creates, cost estimate, retains, signature.

## Consequences

Users see which default came from which profile through `explain`. `pkg remove` prints what is retained and how to destroy it. Drift is visible because installs are Git-backed.


Note · 2026-11-12: the draft [ADR 0024](0024-a-device-is-installed-by-terraform.md) adds a third kind of package content, the device package's contract and its Terraform modules per provider, installed by `mknod` through the platform's runner; day-2 workloads stay with GitOps as decided here.
## Amendment 1 · 2026-11-09 · managed objects are written as intent (user stories US-03 and US-09, L3.2 and L9.3)

**Context.** Walkthrough gap G3 made `release` write the image version to the GitOps repository. Everything else that mutates an object GitOps owns, a canary route weight, a replica count, a rollout-restart annotation, still patched the object directly, and self-heal reverts each within minutes. The shell is imperative and the platform is declarative, and the seam has to be in one place.

**Decision.** Every mutation of an object under GitOps management is written as intent. Management is detected from the tracking label or annotation Argo CD or Flux sets. The session writes the change to the repository and branch the platform's `release_path` names, waits for reconciliation, and records the commit and the resulting object hash in the receipt. This covers `release`, `scale`, route weights, `kill -HUP` under `reload: restart` (a version annotation bump), `mkdir` of a managed topic or namespace, and `chmod` where the ACL object is managed. `explain` prints `managed-by: gitops → via commit to <repo>@<branch>` for every such step. A direct patch to a managed object is refused with exit 3 and the intent spelling; `release_path=direct` is allowed only for namespaces the platform marks as development. Resources outside the clusters that a Terraform state manages are managed objects too: a write to one (a bucket policy, a topic's config, a DNS record) is written as intent to the IaC repository, as a pull request against the module instance that declares it, and waits for the platform's runner to apply; under `iac=refuse` it is refused, and `explain` prints the resource address (revised 2026-11-12, L27.4; the module instances are ADR 0024's).

**Consequences.** The repository must be a device the session can write (ADR 0011 amendment 2). Reconciliation time is part of every unit verb's latency and is printed. Residency and other defaults that the platform sets per namespace (ADR 0011 amendment 3) travel the same way: they are profile values the platform commits, not flags users remember.


## Index of platform defaults · 2026-12-12 · consistency pass M2

Every platform default the ADRs name, listed by the ADR that defines its value and what it bounds; `explain` prints each one it applies. A new default is added here in the same change that defines it.

| Defined in | Defaults |
|---|---|
| [ADR 0003](0003-three-backends-local-first.md) | `transfer_min` |
| [ADR 0004](0004-completion-contract-and-exit-codes.md) | `infra_retries` |
| [ADR 0006](0006-detach-is-not-destroy.md) | `classes`: each class's retention, handling and `hold_max` (amendment 3) |
| [ADR 0008](0008-signal-routing.md) | `spot_loss_max` |
| [ADR 0010](0010-platform-defaults-and-two-package-tiers.md) | `idle_timeout`, `release_path` |
| [ADR 0012](0012-logs-and-queues-are-devices.md) | `fifo_device` |
| [ADR 0013](0013-native-verbs-have-one-shape.md) | `gloss_top_k` |
| [ADR 0014](0014-assisted-completion-the-model-proposes.md) | `completion_device`, `completion_timeout_ms` |
| [ADR 0020](0020-a-session-is-a-journal-not-a-pod.md) | `session_idle`, `session_expire`, `local_max`, `prompt_stale`, `detach_grace` |
| [ADR 0021](0021-a-node-is-tested-before-it-is-trusted.md) | `node_health_policy`, `node_health_budget`, `probe_interval`, `fault_spread`, `collector_stale_max`, `exclusion_max`, `health_suppress`, `verdict_min_confidence` |
| [ADR 0022](0022-the-laptop-lends-a-tree-the-cluster-builds-it.md) | `lend_max`, `lend_file_max`, `lend_exclude`, `lend_data`, `debug_pause_max`, `follow_rebuild_max`, `build_egress`, `dev_mounts`, `worktree_retention` |
| [ADR 0023](0023-telemetry-is-a-device-the-shell-reads.md) | `telemetry_query_max`, `unknown_max` |
| [ADR 0027](0027-convoy-tells-a-group-about-its-own-objects.md) | `notify_max`, `page_before`, `expiry_warn` |
| [ADR 0028](0028-memory-has-a-distance-and-a-domain-is-claimed-whole.md) | `domain_reserve`, `domain_hold_max`, `drain_max` |
| [ADR 0029](0029-a-computers-file-systems-are-in-its-contract-staging-is-a-planned-copy.md) | `stage_keep`, `stage_share_max` |
| [ADR 0030](0030-an-interactive-process-holds-a-computer-while-someone-is-attached.md) | `interactive_idle`, `interactive_max`, `interactive_warn`, `interactive_quota` |
| [ADR 0031](0031-an-edge-computer-is-reached-by-contact-and-known-by-what-it-delivers.md) | `contact_max` |
| [ADR 0032](0032-a-stream-reads-a-pinned-manifest-through-a-window.md) | `stage_max`, `list_max`, `stream_margin`, `stream_share`, `small_object_max` |
| [ADR 0033](0033-a-resident-artifact-is-held-in-a-domain-and-written-out-before-it-goes.md) | `resident_max`, `resident_hold_max`, `hold_vs_stage` |
| [ADR 0034](0034-a-serving-unit-loads-pinned-weights-answers-before-it-is-routed-and-is-metered-per-caller.md) | `serve_margin`, `cold_start_max`, `serve_queue_max`, `idle_replicas_max` |
| [ADR 0035](0035-a-checkpoint-is-committed-by-its-manifest-and-restored-only-when-it-verifies.md) | `checkpoint_keep`, `checkpoint_age_max` |
| [ADR 0036](0036-a-request-carries-its-contract-and-its-user-across-units.md) | `request_budget_max`, `request_depth_max`, `conversation_pin_max` |
| [ADR 0037](0037-a-request-that-waits-is-held-by-the-controller-and-resumes-as-it-began.md) | `request_hold_max`, `request_wait_max`, `delegation_max`, `wait_reminders_max` |

## Rules · 2026-11-09 · from the user-story probes

Each line is a `rule` finding from `docs/user-stories/README.md` written here as decided; the story holds the reasoning.

- **L2.2** (US-02) bands for executables are tagged `declared` in `explain`; the receipt records declared versus observed; a package may provide an estimator hook that reads the job config.
- **L4.3** (US-04) platform default `idle_timeout` per unit class with a GPU; idle is scale-to-zero with volumes retained (ADR 0006); `ps` shows IDLE and the receipt the idle cost. A unit that scales on load is excluded: its autoscaler alone writes its count, and its idle minimum replicas are priced, not removed (ADR 0034 decisions 4 and 6; revised 2026-12-12, consistency pass D2).
- **L7.2** (US-07) metered entries are labelled `declared`; a later `settled` source (provider billing export) reconciles; FinOps sees both; a package whose declared spend is under settled by a platform threshold is flagged in `pkg list`.
- **L7.6** (US-07) `egress:` with hostnames requires `caps: fqdn-policy`; without it the planner refuses or routes through the platform's egress proxy package; `explain` names the mechanism.
- **L12.3** (US-12) consumer units default to `maxSurge: 0`, the cooperative-sticky assignor and a drain on TERM that commits before leaving; printed by `explain`.
- **L16.4** (US-16) `managed-by` under the node names the manager and its object; `rm` on a node is written as intent to that object (ADR 0010 a1), fencing follows the instance's power-off, and the replacement is the manager's; with no manager `rm` is refused and names the `page:` route for the hardware owner.
- **L16.5** (US-16) every `health` source is a capability (`dcgm`, `node-agent`); an absent source reads `unknown`, never `ok`, and `explain` on a GPU plan prints `gpu health: unknown` when `dcgm` is missing.
- **L25.3, L25.6, L25.8, L25.9, L25.12** (US-25) new platform defaults for the inner loop of ADR 0022: `lend_exclude` and `lend_data`, `debug_pause_max`, `follow_rebuild_max`, `build_egress` and `dev_mounts`, each printed by `explain` where it applies (full rules in ADR 0022).
- **L27.15** (US-27) the price files of every provider the platform serves are platform defaults, so `cost --reprice-at` and a script's horizon band can price a target before anything moves (full rule in ADR 0013).
- **L28.8, L28.13** (US-28) device packages band usage-priced resources from contract inputs, and pin module versions per instance so a package upgrade never re-plans instances (full rules in ADR 0024).
- **L29.6, L29.9** (US-29) each computer declares its price model; `release` and `scale` on a module-installed computer write module inputs as intent (full rules in [ADR 0025](0025-a-computer-is-a-device-kubernetes-is-one-driver.md)).
- **L30.2, L30.17** (US-30) a tag that GitOps, CI or a replication rule owns is moved only as intent to its owner; production uses public images only by digest from a platform cache or mirror (full rules in [ADR 0026](0026-a-registry-is-a-device-a-tag-is-a-name-for-a-digest.md)).
- **L31.2, L31.6, L31.15** (US-31) routes never edit schedules or alert rules, and a route kept in GitOps is changed as intent; `notify_max`, `page_before`, `expiry_warn` and working hours are platform defaults (full rules in [ADR 0027](0027-convoy-tells-a-group-about-its-own-objects.md)).
- **L32.5, L32.12** (US-32) `domain_reserve`, `domain_hold_max` and `drain_max` are platform defaults; stranded domain members are priced to the platform's overhead; domain layout belongs to the driver and its install module (full rules in [ADR 0028](0028-memory-has-a-distance-and-a-domain-is-claimed-whole.md)).
- **L33.4, L33.11, L33.16** (US-33) `stage_keep` and `stage_share_max` are platform defaults; staging is priced; lasting file systems are installed by modules and per-process ones by drivers; `explain` warns on file counts above a metadata limit (full rules in [ADR 0029](0029-a-computers-file-systems-are-in-its-contract-staging-is-a-planned-copy.md)).
- **L34.2, L34.13** (US-34) `interactive_idle`, `detach_grace`, `interactive_max`, `interactive_warn` and `interactive_quota` are platform defaults; a platform notebook hub's culler is read as the interactive policy, never overridden (full rules in [ADR 0030](0030-an-interactive-process-holds-a-computer-while-someone-is-attached.md)).
- **L35.6, L35.11** (US-35) link classes are priced per device; on a computer run by a fleet manager, Convoy's intent is merged into the manager's deployment (full rules in [ADR 0031](0031-an-edge-computer-is-reached-by-contact-and-known-by-what-it-delivers.md)).
- **L36.2, L36.6** (US-36) `stage_max`, `list_max`, `stream_margin`, `stream_share` and `small_object_max` are platform defaults; a stream's requests are priced, and archive restores are priced steps (full rules in [ADR 0032](0032-a-stream-reads-a-pinned-manifest-through-a-window.md)).
- **L37.2, L37.6** (US-37) `resident_max`, `resident_hold_max` and `hold_vs_stage` are platform defaults; holding is priced to the holder's group; handles never live in objects a GitOps tool manages (full rules in [ADR 0033](0033-a-resident-artifact-is-held-in-a-domain-and-written-out-before-it-goes.md)).
- **L38.2, L38.6, L38.14, L38.16** (US-38) `serve_margin`, `cold_start_max`, `serve_queue_max` and `idle_replicas_max` are platform defaults; a load-scaled unit's range is intent under GitOps; minimum replicas and tokens are priced (full rules in [ADR 0034](0034-a-serving-unit-loads-pinned-weights-answers-before-it-is-routed-and-is-metered-per-caller.md)).
- **L39.2, L39.6** (US-39) `checkpoint_keep` and `checkpoint_age_max` are platform defaults; retention is never a device lifecycle rule; checkpoint stalls and storage are priced (full rules in [ADR 0035](0035-a-checkpoint-is-committed-by-its-manifest-and-restored-only-when-it-verifies.md)).
- **L40.2, L40.15** (US-40) `request_budget_max`, `request_depth_max` and `conversation_pin_max` are platform defaults; an agent's routing is intent under GitOps (full rules in [ADR 0036](0036-a-request-carries-its-contract-and-its-user-across-units.md)).
- **L41.2, L41.6** (US-41) `request_hold_max`, `request_wait_max`, `delegation_max` and `wait_reminders_max` are platform defaults; a request's timers are never objects in a managed namespace; waiting state is priced on its own line (full rules in [ADR 0037](0037-a-request-that-waits-is-held-by-the-controller-and-resumes-as-it-began.md)).
- **L42.8** (US-42) each component of a fleet manager deployment has one writer; a component another source declares is offered as intent there (full rule in [ADR 0031](0031-an-edge-computer-is-reached-by-contact-and-known-by-what-it-delivers.md)).
