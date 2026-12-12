# US-41 · The answer comes on Thursday: an agent request that waits days on a person and on batch work

| Field | Value |
|---|---|
| Primary persona | AI |
| Secondary personas | SEC, FIN, SRE, DEV, DBA |
| Workload class | long-running agent requests: a claims agent, run as a unit, takes a claim from a customer, starts a 40-minute fraud-scoring batch, waits days for the customer's missing document and for an adjuster's approval above $5 000, and then pays through another group's payment tool; about 1 800 requests are waiting at any time; ADR 0036 bounds a request by its caller's deadline, and these requests outlive their callers, their replicas and their users' tokens |
| Walkthrough | written against [ADR 0036](../adr/0036-a-request-carries-its-contract-and-its-user-across-units.md) decisions 1 to 5 and 8, [ADR 0017](../adr/0017-approvals-are-objects-on-the-process.md) decisions 1, 4, 5, 7 and 10, [ADR 0020](../adr/0020-a-session-is-a-journal-not-a-pod.md) decisions 1 and 2, [ADR 0004](../adr/0004-completion-contract-and-exit-codes.md) amendment 3, [ADR 0013](../adr/0013-native-verbs-have-one-shape.md) decisions 4, 5 and 7, [ADR 0016](../adr/0016-identity-is-a-user-rights-belong-to-groups.md) decisions 4 and 5, [ADR 0027](../adr/0027-convoy-tells-a-group-about-its-own-objects.md) decisions 3 and 4, [ADR 0010](../adr/0010-platform-defaults-and-two-package-tiers.md) amendment 1, [ADR 0007](../adr/0007-secrets-are-references.md) amendment 2, and the command map rows for `wait` and `ps`; it follows US-40 |
| Gaps already closed there | G7 (secrets as references), G8 (token budgets) |
| Milestones needed | M2, M3, M6, M7, M8, M11 |
| Findings in this document | L41.1 – L41.19 |

## 1. Story

**As an** AI engineer who runs the claims agent, **I want** a request that must wait for a fraud score, a customer's document or an adjuster's approval to be put aside and picked up again, by any replica, days later, with the same rights it started with and no more, **so that** a claim is neither lost when a node is drained nor paid twice when the customer uploads twice, and so that whatever holds it while it waits also says what it holds, for how long, and what it costs.

**Context.** After US-40 the platform runs ADRs 0001 to 0036. A request is an object the gateway creates; it carries its caller's remaining deadline and budget, its user, class and residency (ADR 0036 decision 2), its calls end at the deadline, and cancelling it cancels them. An approval is an object on a process, and a gated process suspends until it is answered (ADR 0017 decisions 1 and 4), whether a person or an agent reached the gate (decision 10). The controller, not a session or a pod, holds receipts, gates and holds (ADR 0020 decision 1). A request lives inside one replica for as long as its caller's connection, and nothing says what it becomes when it must wait three days.

## 2. Actors and identities

| Role | Who | Identity Convoy sees | Notes |
|---|---|---|---|
| Owns the agent | `farid` | user `farid`, group `claims` | unit `claims-agent` |
| Files claims | customers | none; the claims app asserts them | unit `claims-app`, group `claims` |
| Approves payouts above $5 000 | `rosa` | user `rosa`, group `adjusters` | |
| Owns the payment tool | `payments` | group `payments` | unit `payments`, `effects: write` |
| Owns the fraud scorer | `risk` | group `risk` | executable `fraud-score`, 40 minutes on one GPU |
| Owns the data's class | `amara` | user `amara`, group `security` | medical records in claims are `class=restricted` |
| Manages the `claims` namespace | Argo CD | `svc:platform` | |
| Pays | FinOps | group `finops` | |

## 3. Preconditions

- **Capabilities** (`caps`): on `h100-a`: the gateway with request contexts (ADR 0036), `claims-agent` at 4 to 30 replicas, the GPU queue for `fraud-score`; the claims documents bucket on `/dev/obj/by-id/s3-claims-euc1`.
- **Packages**: an agent framework in the `claims-agent` image; the claims app's own approval screen; a mail relay the agent can reach.
- **Platform defaults** `explain` must print: for an agent unit whose requests may wait, what a request may wait on, how long it may wait and with what deadline, where its state is kept while it waits and at what class, how its user's rights are checked when it resumes, which release it resumes under, and what a waiting request costs.

## 4. Main path

```bash
# Monday 09:12 · a customer files a claim through claims-app
#  claims-agent's request reads the policy, starts fraud-score with batch, and must wait 40 minutes;
#  nothing lets a request wait beyond its caller; the framework keeps it in the replica's memory  (L41.1)
#  claims-app's HTTP call holds the connection; the gateway ends it at 60 s; claims-app retries;
#  a second request starts a second fraud-score                                                   (L41.3)
#  the request carried claims-app's 10-second deadline; fraud-score, its child, is ended at 10 s (L41.13)
#  the agent works around it by creating a CronJob per claim to "check back" in the claims
#  namespace; Argo CD prunes 1 800 of them overnight                                              (L41.2)

# Monday 11:00
#  fraud-score fails with exit 1; the agent polled its pod, which was garbage-collected; the
#  claim sits for 9 days and nobody is told                                                       (L41.8)
#  1 800 waiting requests are held in replicas' memory; the autoscaler scales on memory to 30
#  replicas that do nothing but wait                                                               (L41.6)

# Tuesday · the platform drains h100-a's nodes for an upgrade; the replicas holding 600 waiting
#  requests end, and the requests with them                                                       (L41.9)
#  the waiting state, kept now in a table the agent writes, holds every uploaded medical record
#  inline, with no class and no end                                                               (L41.12)

# Wednesday · rosa approves a payout of $7 400
#  she approves on claims-app's own screen; nothing records it in the request or the receipt;
#  any claims-app user could have pressed the button                                             (L41.10)
#  the claim was filed by rosa's cousin, and rosa had edited the claim's documents                (L41.11)
#  the agent resumes with svc:claims, because the customer's delegated token expired on Monday;
#  rosa's own token had expired too                                                               (L41.5)
#  the policy was cancelled on Tuesday; the agent pays from the coverage it read on Monday        (L41.7)

# Thursday · the customer uploads the missing document twice; two events resume the request;
#  two payments are attempted                                                                     (L41.15)
#  farid releases claims-agent version 8 at 10:00; 300 requests that started under version 7
#  resume under version 8, whose state schema differs, and fail                                  (L41.14)
#  the agent mailed the customer 14 reminders through its own relay and never told rosa          (L41.16)
#  412 claims from customers who never came back are still waiting a month later, with their
#  fraud scores, documents and payout reservations                                                (L41.4)

$ wait claims-agent/requests/r-4f1c      # farid, from the session
#  wait has no subject for a request                                                              (L41.17)
#  farid asks Convoy to run the claim's compensation steps when a payment fails                  (L41.18)
#  amara asks how Convoy knows the customer is who claims-app says                               (L41.19)
```

| Step | Convoy object | Kubernetes or framework object | Where the state lives |
|---|---|---|---|
| a waiting claim | a request, until its replica ends | the framework's in-memory state, then a table the agent writes | a replica, then a database |
| "check back tomorrow" | none | a CronJob per claim | a namespace Argo CD manages |
| the fraud score | a `batch` process | a Job | the GPU queue, then a garbage-collected pod |
| the adjuster's approval | none | a row in claims-app's database | claims-app |
| the customer's rights on resume | none | an expired delegated token, or the agent's own | nowhere |

## 5. Abstraction coverage

| # | Aspect | Touched | How this story uses it | What to verify |
|---|---|---|---|---|
| A1 | Pipe: staged artifact, content id, cache | ● | inputs read on Monday, used on Wednesday (L41.7) | AC-41.7 |
| A2 | Command: class, annotation, executable fields | ○ | the agent's declared waits (L41.13) | AC-41.13 |
| A3 | Session: mount table, env, cwd, attach and detach | ○ | `wait` on a request from the session (L41.17) | AC-41.17 |
| A4 | Backend selection | ○ | a request resumed on another computer (L41.9) | AC-41.9 |
| A5 | Completion contract | ● | a waiting request's deadline (L41.4, L41.13) | AC-41.4, AC-41.13 |
| A6 | Device tree | ○ | where waiting state is kept (L41.12) | AC-41.12 |
| A7 | Signals and lifecycle | ● | suspend and resume (L41.3, L41.8) | AC-41.3, AC-41.8 |
| A8 | Secrets as references | ● | a delegated credential across days (L41.5) | AC-41.5 |
| A9 | Cost | ● | replicas held by waiting requests (L41.6) | AC-41.6 |
| A10 | Identity and authorization | ● | the user's rights on resume (L41.5); the approver's independence (L41.11) | AC-41.5, AC-41.11 |
| A11 | Platform defaults and `caps` | ● | `request_hold_max`, `request_wait_max`, `delegation_max`, `wait_reminders_max` | AC-41.3, AC-41.4 |
| A12 | Storage | ● | medical records in waiting state (L41.12) | AC-41.12 |
| A13 | Networking | ● | a 202 and a status path instead of a held connection (L41.3) | AC-41.3 |
| A14 | Time and queueing | ● | waits of minutes to weeks; reminders (L41.4, L41.16) | AC-41.4, AC-41.16 |
| A15 | Audit, receipts, retention and `replay` | ● | an approval outside the receipt (L41.10) | AC-41.10 |
| A16 | Durability | ● | waiting requests lost with their replicas (L41.9) | AC-41.9 |

## 6. Loophole probes

| # | Probe | Question for this story | Design answer | Finding |
|---|---|---|---|---|
| P1 | Imperative verb, declarative owner | a CronJob per claim in a namespace Argo CD manages | ADR 0010 amendment 1: managed objects are intent | **L41.2** |
| P2 | POSIX semantics that cannot hold | a call held open for 40 minutes, retried at 60 s | ADR 0036 decision 4: a request ends with its caller | **L41.3** |
| P3 | Orphaned or lost state | claims from customers who never came back, waiting a month | ADR 0017 decision 7: timeout cancels an approval | **L41.4** |
| P4 | Identity leak or escalation | a resume as the agent's service identity after the user's token expired | ADR 0036 decision 5: a request acts as its user | **L41.5** |
| P5 | Invisible cost | 30 replicas held by waiting requests | ADR 0034 decision 6 prices minimum replicas | **L41.6** |
| P6 | Lying cache | a payout from coverage read three days before | ADR 0001: content ids; ADR 0023 decision 3: settled reads | **L41.7** |
| P7 | Silent failure | a failed child that no one woke the request for | ADR 0017 decision 8: `wait` returns the outcome | **L41.8** |
| P8 | Partial fleet | a drain that ends the replicas holding waiting requests | ADR 0020 decision 1: the controller holds what outlives a pod | **L41.9** |
| P9 | Created elsewhere | an approval given in the app's own screen | ADR 0017 decision 9: one object, every gate | **L41.10** |
| P10 | Multi-party action | an adjuster approving a claim she edited, for a relative | ADR 0017 decision 7: quorum counts people | **L41.11** |
| P11 | Data at rest | medical records held inline in waiting state | ADR 0036 decision 9: what a request leaves carries its class | **L41.12** |
| P12 | Process-tree inheritance | a 40-minute child that inherited a 10-second deadline | ADR 0004 amendment 3 as revised by L40.17 | **L41.13** |

Seven more questions without a probe: can a request wait at all (**L41.1**, open); what release does a request resume under (**L41.14**, rule); is a second upload a second resume (**L41.15**, rule); who is told that a request waits on them (**L41.16**, rule); can `wait` take a request (**L41.17**, amend); does Convoy run compensation steps (**L41.18**, accepted); and does Convoy know who a customer is (**L41.19**, accepted).

## 7. Failure matrix

| Failure | Detected by | Exit | Receipt says | Recovery verb |
|---|---|---|---|---|
| a wait passes `request_wait_max` | the controller (L41.4) | the request ends; its children end; its holds are released | what it waited on, and since when | none |
| a child the request waits on fails | the controller (L41.8) | the request resumes with the child's exit | the child, its code and its receipt | the agent's own handling |
| the user's rights changed while waiting | the resume (L41.5) | the request ends with exit 3 for that step | the right that changed | a new request |
| a replica holding a request ends | the controller (L41.9) | none; the request resumes on another replica | the replica and the resume | none |
| an input changed while waiting | the resume (L41.7) | none; the input is read again before any write | the input, both versions | none |
| a second event for a wait already answered | the controller (L41.15) | none; recorded and ignored | the event and the wait it matched | none |
| a release changes the state schema | `release` (L41.14) | 3 without a declared migration | the requests waiting under the old release | release with a migration |

## 8. Acceptance criteria

- **AC-41.2** Given a request that must wait, then its timers and waits are held by the controller on the request, never as objects the agent creates in a namespace another owner manages.
- **AC-41.3** Given a request that waits longer than `request_hold_max`, then it is suspended: the caller gets 202 with the request's id and its status path, the caller's connection ends, and the request resumes when what it waits on arrives; a caller's retry with the same idempotency key gets the same request.
- **AC-41.4** Given a suspended request, then it has a wait deadline from the agent's declared wait policy, capped by `request_wait_max`; at that deadline its waits are cancelled, its children end, its holds are released, and the receipt says what it waited on.
- **AC-41.5** Given a suspended request with a user, then it keeps no user token; it keeps a delegation bounded to the request and to `delegation_max`, and on resume the gateway exchanges it again under the user's current rights; a right the user has lost since is refused, never replaced by the agent's identity.
- **AC-41.6** Given suspended requests, then they hold no replica and no memory of the unit; replicas scale on active requests; the receipt prices waiting state on its own line.
- **AC-41.7** Given a suspended request, then the inputs it read are recorded with their versions; on resume, before any step declared `effects: write`, an input whose source has a newer version is read again, and the receipt shows both versions.
- **AC-41.8** Given a request waiting on a child process, an approval or an event, then the controller resumes it on the outcome, whatever the outcome; a wait with nothing that can answer it is refused when it is made; `ps` shows waiting requests, what they wait on and since when.
- **AC-41.9** Given a suspended request, then its state is in the controller's journal in the request's residency, and it resumes on any replica of its unit, on any computer of that residency.
- **AC-41.10** Given a request that waits on a person's approval, then the approval is an ADR 0017 approval object; an app's own screen answers it through that object under the approver's identity; nothing else resumes a gated step.
- **AC-41.11** Given an approval a request waits on, then the approver is neither the request's user nor anyone who changed the inputs the gated step uses, and the approval's quorum follows ADR 0017 decision 7.
- **AC-41.12** Given a suspended request, then its state carries the request's class and residency; payloads above a small bound are stored as artifacts by reference with that class's retention, not in the journal; all of it is deleted at the end of the request plus the class's retention.
- **AC-41.13** Given a request that suspends, then its deadline becomes the wait deadline of AC-41.4, recorded in the request; children started after it suspends inherit that deadline and the request's remaining budget, not its first caller's connection deadline.
- **AC-41.14** Given a suspended request, then it records the agent release it began under and resumes under it while that release is kept; a release that changes the agent's state schema declares a migration or is refused with exit 3, and `explain release` shows the requests waiting under each release.
- **AC-41.15** Given a wait, then it has an id; the first event that matches it resumes the request, later ones are recorded and ignored, and steps declared `effects: write` keep their idempotency keys across resumes.
- **AC-41.16** Given a request that waits on a platform user, then the wait raises an event to that user's group through ADR 0027, with reminders bounded by `wait_reminders_max`; a wait on someone outside the platform is the calling app's to notify, and the request records the app's notices.
- **AC-41.17** Given `wait`, then a request is one of its subjects (`wait <unit>/requests/<id>`), returning when the request ends with its outcome as the exit code.

## 9. Persona lenses

- **AI**: wants a request to wait days and resume anywhere, under the release and rights it began with.
- **SEC**: wants no resume as the agent's identity, no approver approving her own edit, and medical records out of the journal.
- **FIN**: wants waiting to cost storage, not 30 replicas, and a claim never paid twice.
- **SRE**: wants a node drain not to lose a claim, and a failed fraud score to wake the request, not sit for nine days.
- **DEV**: wants to return 202 and a status path, not hold a connection for 40 minutes.
- **DBA**: wants abandoned claims to end, releasing what they reserved.

## 10. Findings

| Id | Probe | Finding | Proposed disposition | Touches |
|---|---|---|---|---|
| L41.1 | none | A request cannot wait. ADR 0036 ends a request with its caller's connection and deadline, ADR 0017 suspends a process at a gate, and the controller keeps what outlives a pod (ADR 0020), but nothing lets a request be suspended for days, held outside its replica, woken by a child's exit, an approval or an outside event, resumed by any replica under its first release and its user's current rights, or ended when nothing comes. | **open** (drafted 2026-12-12 in [ADR 0037](../adr/0037-a-request-that-waits-is-held-by-the-controller-and-resumes-as-it-began.md): a request that waits is suspended and held in the controller's journal, answering its caller 202 with a status path; it waits on child processes, approvals, timers or outside events, each wait with an id; its wait deadline is declared and inherited by its children; waiting holds no replica and is priced as storage; it resumes on any replica under the release it began under, with a delegation re-exchanged under the user's current rights; inputs are read again before writes; approvals are ADR 0017 objects with an independent approver; waiting state keeps its class). The record asked for: a suspended state for requests held in the controller's journal; waits on child processes, approvals, timers and outside events, each with an id; a wait deadline from a declared policy; resumption on any replica under the original release; delegation that is re-exchanged under current rights; inputs re-read on resume before writes; waiting state with its class; `wait` on a request | ADR 0036 d1, d2, d4; ADR 0017 d4; ADR 0020 d1 |
| L41.2 | P1 | The agent created a CronJob per claim to "check back"; Argo CD pruned 1 800 of them. | **rule** (applied: ADR 0037 rules; ADR 0010 rules; ADR 0020 rules): a request's timers and waits are held by the controller on the request, never as objects the agent creates in a namespace another owner manages | ADR 0010 a1; ADR 0020 d1 |
| L41.3 | P2 | A 40-minute wait held the caller's connection; the gateway ended it at 60 s, and the retry started a second fraud score. | **rule** (applied: ADR 0037 rules; ADR 0036 rules; ADR 0019 rules): a request that waits longer than `request_hold_max` is suspended: the caller gets 202 with the request id and its status path, and the request resumes when what it waits on arrives; a retry with the same idempotency key gets the same request | ADR 0036 d4; ADR 0019 d9 |
| L41.4 | P3 | 412 abandoned claims were still waiting a month later with their scores, documents and payout reservations. | **rule** (applied: ADR 0037 rules; ADR 0017 rules; ADR 0004 rules; command map): a suspended request's wait deadline comes from the agent's declared wait policy, capped by `request_wait_max`; at it, waits are cancelled, children end, holds are released, and the receipt says what was waited on | ADR 0017 d7; ADR 0004 a3 |
| L41.5 | P4 | The agent resumed as `svc:claims` because the customer's and the adjuster's tokens had expired. | **rule** (applied: ADR 0037 rules; ADR 0036 rules; ADR 0016 rules; ADR 0020 rules; command map): a suspended request keeps no user token but a delegation bounded to the request and to `delegation_max`; on resume the gateway exchanges it again under the user's current rights, and a lost right is refused, never replaced by the agent's identity | ADR 0036 d5; ADR 0016 d4; ADR 0020 d4 |
| L41.6 | P5 | 1 800 waiting requests held 30 replicas' memory, and the autoscaler scaled on it. | **rule** (applied: ADR 0037 rules; ADR 0034 rules; ADR 0010 rules; command map): suspended requests hold no replica or memory; replicas scale on active requests; the receipt prices waiting state on its own line | ADR 0034 d4, d6; ADR 0010 |
| L41.7 | P6 | A payout on Wednesday used coverage read on Monday from a policy cancelled on Tuesday. | **rule** (applied: ADR 0037 rules; ADR 0001 rules; ADR 0023 rules): a suspended request records the versions of the inputs it read; on resume, before any `effects: write` step, inputs whose source has a newer version are read again, and the receipt shows both | ADR 0001; ADR 0023 d3 |
| L41.8 | P7 | `fraud-score` failed, the agent polled a garbage-collected pod, and the claim sat for nine days. | **rule** (applied: ADR 0037 rules; ADR 0017 rules; ADR 0013 rules; command map): the controller resumes a request on the outcome of what it waits on (a child's exit, an approval, an event), whatever the outcome; a wait nothing can answer is refused when made; `ps` shows waiting requests, what they wait on and since when | ADR 0017 d8; ADR 0013 d5 |
| L41.9 | P8 | A node drain ended the replicas holding 600 waiting requests, and the requests with them. | **rule** (applied: ADR 0037 rules; ADR 0020 rules; ADR 0025 rules): a suspended request's state is in the controller's journal in its residency, and it resumes on any replica of its unit, on any computer of that residency | ADR 0020 d1, d2; ADR 0025 d4 |
| L41.10 | P9 | The adjuster approved in the app's own screen; nothing recorded it, and any app user could have pressed the button. | **rule** (applied: ADR 0037 rules; ADR 0017 rules): an approval a request waits on is an ADR 0017 approval object; an app's own screen answers it through that object under the approver's identity, and nothing else resumes a gated step | ADR 0017 d1, d5, d9 |
| L41.11 | P10 | `rosa` approved a claim she had edited, filed by a relative. | **rule** (applied: ADR 0037 rules; ADR 0017 rules; ADR 0016 rules): the approver of a request's gated step is neither the request's user nor anyone who changed the inputs that step uses; quorum follows ADR 0017 decision 7 | ADR 0017 d7; ADR 0016 d7 |
| L41.12 | P11 | Waiting state held medical records inline, with no class and no end. | **rule** (applied: ADR 0037 rules; ADR 0036 rules; ADR 0007 rules; ADR 0006 rules; command map): a suspended request's state carries its class and residency; payloads above a small bound are artifacts by reference with the class's retention; all of it is deleted at the request's end plus that retention | ADR 0036 d9; ADR 0007 a2; ADR 0006 a1 |
| L41.13 | P12 | `fraud-score` inherited the caller's 10-second deadline and was ended at 10 s. | **rule** (applied: ADR 0037 rules; ADR 0036 rules; ADR 0004 rules): a suspending request's deadline becomes its wait deadline, recorded in the request; children started after it suspends inherit that deadline and the remaining budget, not the first caller's connection deadline | ADR 0004 a3 (L40.17); ADR 0036 d2 |
| L41.14 | none | 300 requests begun under version 7 resumed under version 8 with a different state schema, and failed. | **rule** (applied: ADR 0037 rules; ADR 0036 rules; ADR 0013 rules; command map): a suspended request records the release it began under and resumes under it while that release is kept; a release that changes the state schema declares a migration or is refused with exit 3; `explain release` shows the requests waiting under each release | ADR 0013 d7; ADR 0036 d6 |
| L41.15 | none | A document uploaded twice resumed the request twice, and two payments were attempted. | **rule** (applied: ADR 0037 rules; ADR 0036 rules): each wait has an id; the first matching event resumes the request, later ones are recorded and ignored; `effects: write` steps keep their idempotency keys across resumes | ADR 0036 d5 (L40.16) |
| L41.16 | none | The agent mailed the customer 14 reminders through its own relay and never told the adjuster. | **rule** (applied: ADR 0037 rules; ADR 0027 rules): a wait on a platform user raises an event to that user's group through ADR 0027, with reminders bounded by `wait_reminders_max`; a wait on someone outside the platform is the calling app's to notify, and the request records its notices | ADR 0027 d3, d4; ADR 0019 d4 |
| L41.17 | none | `wait` has no subject for a request. | **amend** (applied: ADR 0013 d5 revised) ADR 0013 decision 5: `wait` gains a fifth subject (count corrected by consistency pass A1), a request (`wait <unit>/requests/<id>`), returning when the request ends, with its outcome as the exit code | ADR 0013 d5 |
| L41.18 | none | Compensating steps when a later step fails are the agent's logic. | **accepted**: Convoy suspends, resumes, bounds and records requests; it does not run a workflow's compensation or sagas, which are the agent's | ADR 0036 d10 |
| L41.19 | none | A customer's identity is asserted by the claims app. | **accepted**: users outside the platform are the calling app's to authenticate; Convoy records the app's assertion and acts within the app's group's rights | ADR 0016 d2 |
