# Toolbox

The image every compiled stage runs in (ROADMAP M1): GNU utilities with `LC_ALL=C` pinned, `tini` as init, the artifact helpers, the merge programs and the annotation database. The plans in [docs/pipeline-compiler.md](../docs/pipeline-compiler.md) §9 call these helpers by name.

## Artifact helpers

| Helper | What it does | Exit codes |
|---|---|---|
| `convoy-put <key>` | writes stdin under `<key>`, inlined in the ref when it is at most `CONVOY_INLINE_MAX` bytes; prints the content id (`sha256:…`) on stderr | 0, 64 usage or a bad `CONVOY_INLINE_MAX`, 74 I/O |
| `convoy-get <key>` | verifies the bytes against the content id in the ref, then writes them to stdout | 0, 64, 65 bytes do not match the id, 66 no such key, 74 |
| `convoy-get-all <prefix> [--as-files <dir>]` | reads every artifact directly under `<prefix>` in partition order (the number that ends the name, so `part-2` before `part-10`); concatenates them on stdout (the `concat` merge) or writes each to `<dir>/<name>` | 0, 64, 65, 66 nothing under the prefix, 74 |

The exit codes are the `sysexits.h` ones, as `transient_exit_codes: [75]` in the annotation database already is. They are a stage's own codes; the plan's codes (0 to 3) are ADR 0004's.

**Store layout (M1: a local directory, `CONVOY_STORE=/path`).** A key is a ref under `refs/<key>`. Its first line is `sha256:<hex> <size>`, the content id and size (ADR 0001).

- **Small outputs are inlined** (`docs/pipeline-compiler.md` §4). An artifact of at most `CONVOY_INLINE_MAX` bytes (default 262144, 256 KiB, Argo's result limit; 0 turns inlining off) is written into its ref: the first line ends in ` inline` and the bytes follow it. Writing it is one request and reading it is one, so the next stage skips the second fetch. The Argo backend (M4) will pass the same bytes as a step result.
- **Larger outputs are blobs.** The bytes are stored once by content id under `blobs/sha256/<hex>`, so equal content is deduplicated, and the ref only names them: two requests to write and two to read.

`convoy-put` renames the ref into place only after the bytes are complete, so a reader never sees a key whose upload has not finished. Keys are relative paths of `A-Z a-z 0-9 . _ - /` without `..`. The object-store backends, one per topology at `/dev/obj/by-topology/<t>/cas`, come with M4.

**Metering.** When `CONVOY_METER` names a file, every helper appends one tab-separated line per operation: `op key bytes requests content-id mode`, where `op` is `put`, `get`, or `list` for `convoy-get-all`, `requests` is what the operation cost the store (1 inlined, 2 for a blob) and `mode` is `inline` or `blob`. The receipt adds these at the provider's list price (`docs/debate-review.md`, artifact-store metering).

## Annotation database

`annotations.yaml` holds 67 commands and 5 executables (version 0.2, 2026-12-14), past M1's 60. A command not in it is `unknown` and runs on one node. CI checks its shape: at least 60 commands, known classes, integer `exit_ok` lists, and a merge program behind every `merge`, with a `convoy-*` program present in `bin/` unless it is marked `state: to-do`.

`rev` and `colrm` come from util-linux and read wide characters, so under the toolbox's `LC_ALL=C` they exit 1 on any byte above 127, on one machine or partitioned alike; their entries say so.

## Merge programs

| Name in `annotations.yaml` | Program | State |
|---|---|---|
| `concat` | `cat`, or `convoy-get-all <prefix>` | done |
| `sort -m` | GNU `sort -m` | done |
| `sum-by-key` | `convoy-merge-sum-by-key [file…]`: merges per-partition `uniq -c` outputs and adds the counts of equal lines, printed as GNU `uniq -c` prints them; refuses an unsorted input or a line that is not `<count> <line>` (exit 65) | done |
| `sum` | `convoy-merge-sum [file…]` (for `wc` and `grep -c`): adds one count line per partition column by column and prints the total as GNU `wc` prints counts read from a pipe, one count bare and several as `%7d` separated by a space; refuses lines that are not integers or that differ in columns (65). `wc < file` on one machine pads to the file's size instead, so the merged output matches `cat file \| wc` | done |
| `offset-renumber` | `convoy-merge-renumber [nl options] -- part…` (for `nl`): numbers each partition from where the one before it stopped, counting the lines the body style numbers (`-b t`, the default, skips empty lines), in partition order; refuses `-l`, `-d` and `-p` (64) and section delimiter lines, where `nl` resets its numbering (65) | done |

## The M1 exit test

[`test/m1-exit.sh`](test/m1-exit.sh) runs `grep | sort | uniq -c` over 64 generated files as three compiled plans (merge by `sort -m | uniq -c`, by `sum-by-key`, and a `grep` with the `concat` merge) and checks each is byte-identical to GNU over the concatenation. It then checks partition order, deduplication, metering, and that a damaged artifact, a missing key and an input `sum-by-key` cannot merge are each refused with their exit code. The files include duplicates across partitions, blanks, tabs, carriage returns, bytes above 127, an empty file and two files without a final newline. It checks inlining: the limit falls at exactly 256 KiB, every read of an inlined partition costs one request, plan A run with inlining off still matches GNU, and a damaged inlined artifact and a damaged blob are both refused. It checks the `sum` merge for `wc`, `wc -l`, `-w`, `-c`, `-lw` and `grep -c`, and `offset-renumber` for `nl` with five option sets, each against GNU over the concatenation, and their refusals. Last, it checks the annotation database's stateless claim, f(concat(parts)) = concat(f(parts)), for each stateless command the environment has (and the stateless subset of `sed` and `awk`), over the same partitions; a command that fails over the whole input must fail in the plan too.

It refuses to run unless `cat`, `sort`, `uniq`, `sha256sum`, `wc` and `grep` are GNU and `sh` has a working `pipefail`: some distributions now ship other implementations under those names (Ubuntu 26.04 ships uutils coreutils and keeps GNU as `gnusort` and so on). CI builds the image and runs the test inside it:

```sh
docker build -t convoy-toolbox toolbox
docker run --rm convoy-toolbox sh /usr/local/lib/convoy/test/m1-exit.sh
```

From a checkout with GNU tools first in `PATH`, `sh toolbox/test/m1-exit.sh` runs the same test against the helpers in `toolbox/bin/`.

## M1 state

M1 closed on 2026-12-15 with every deliverable in `ROADMAP.md`: the image with `tini` as init, `LC_ALL=C`, the three helpers with hashing, metering and inlining, the four merge programs, 67 annotated commands, and the exit test passing in the image. Not covered, and not asked of M1: the image is built in CI but not published to a registry, and no test yet shows `tini` forwarding a signal to the process.
