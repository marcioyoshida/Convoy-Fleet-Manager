#!/bin/sh
# M1 exit test (ROADMAP.md): a partitioned `grep | sort | uniq -c` over 64 local files produces
# byte-identical output to GNU coreutils run once over their concatenation.
#
# The plans below are what the compiler emits for one Job per stage (docs/pipeline-compiler.md
# §9.1), run here on one machine with `xargs -P` instead of an Indexed Job, against a local
# artifact store. Three plans over the same 64 files:
#   A  map grep | sort            merge sort -m | uniq -c        (compiler §9.1)
#   B  map grep | sort | uniq -c  merge convoy-merge-sum-by-key  (annotations.yaml, uniq -c)
#   C  map grep                   merge concat                   (stateless class)
# and the helpers' own guarantees: verification, deduplication, metering, partition order.
#
# usage: m1-exit.sh [workdir]      (the workdir is created, and kept for inspection on failure)
# The reference tools must be GNU: run it in the toolbox image, or with GNU tools first in PATH.
set -eu
export LC_ALL=C LANG=C

here=$(cd "$(dirname "$0")/.." && pwd)
# From a checkout, use the helpers beside this test; in the image they are installed on PATH.
[ -x "$here/bin/convoy-put" ] && PATH="$here/bin:$PATH"
work=${1:-$(mktemp -d "${TMPDIR:-/tmp}/convoy-m1.XXXXXX")}
mkdir -p "$work"
export CONVOY_STORE="$work/store" CONVOY_METER="$work/meter.tsv"
rm -rf "$CONVOY_STORE" "$CONVOY_METER" "$work/in" "$work/out"
mkdir -p "$work/in" "$work/out"

failed=0
ok()   { echo "ok    $*"; }
fail() { echo "FAIL  $*" >&2; failed=1; }
stop() { echo "FAIL  $*" >&2; echo "work directory kept: $work" >&2; exit 1; }

# --- 0. the reference is GNU, and the shell has pipefail ------------------------------
for t in cat sort uniq sha256sum wc nl; do
  "$t" --version 2>/dev/null | head -n 1 | grep -q 'GNU coreutils' ||
    stop "$t is not GNU coreutils ($(command -v "$t")); the exit criterion compares to GNU"
done
grep --version 2>/dev/null | head -n 1 | grep -q 'GNU grep' || stop "grep is not GNU grep ($(command -v grep))"
sh -o pipefail -c 'false | true' 2>/dev/null && stop "sh has no working pipefail"
sh -o pipefail -c 'true' 2>/dev/null || stop "sh does not accept -o pipefail, which every compiled stage uses"
ok "reference tools are GNU ($(sort --version | head -n 1)); sh has pipefail"

# --- 1. sixty-four input files -------------------------------------------------------
# Deterministic, and built to catch merge mistakes: duplicate lines across partitions,
# leading and trailing blanks, tabs, carriage returns, empty lines, digits that sort as text,
# bytes above 127, upper case that sorts before lower case, one empty file, and two files with
# no final newline (one in the middle, one last).
awk -v dir="$work/in" '
  function rnd(n) { seed = (seed * 16807) % 2147483647; return seed % n }
  BEGIN {
    split("error|ERROR|err|warn|info|  error|error\t|terror|Error", lvl, "|")
    nt = split("disk|net|db|auth|7|007|10|9| |a b|caf\303\251|\377byte|z|Z|_x|-x|eol \r|tab\tin|" \
               "timeout|disk |disk\t|zz|a|A|b|B|0|00|" , tok, "|")
    seed = 42
    for (f = 0; f < 64; f++) {
      file = sprintf("%s/f%02d.log", dir, f)
      printf "" > file
      if (f == 17) { close(file); continue }               # an empty file
      lines = 1500 + (f * 37) % 700
      for (i = 0; i < lines; i++) {
        r = rnd(100)
        if (r < 3) line = ""
        else if (r < 5) line = "error"
        else if (r < 7) line = sprintf("error %d", rnd(20))
        else line = lvl[1 + rnd(9)] " " tok[1 + rnd(nt)] (rnd(10) == 0 ? " " : "")
        printf "%s\n", line > file
      }
      if (f == 31) printf "error tail of f31 without newline" > file
      if (f == 63) printf "error last line without newline" > file
      close(file)
    }
  }'
nfiles=$(ls "$work/in" | wc -l)
[ "$nfiles" -eq 64 ] || stop "generated $nfiles files, not 64"
ok "64 input files, $(cat "$work/in"/*.log | wc -l) lines, $(cat "$work/in"/*.log | wc -c) bytes"

# --- 2. the reference: GNU over the concatenation -------------------------------------
cat "$work/in"/*.log | grep err | sort | uniq -c > "$work/out/ref.counts"
cat "$work/in"/*.log | grep err > "$work/out/ref.grep"

# --- 3. stage 0: local files become artifacts, partitions end on line ends ---------------
# A file that does not end in a newline shares a partition with the next file, because `cat`
# joins its last line to the next file's first line (docs/pipeline-compiler.md §4, M1 note).
p=0; open=0
for f in "$work/in"/*.log; do
  printf '%s\n' "$f" >> "$work/group"
  if [ -s "$f" ]; then
    if [ "$(tail -c 1 "$f" | wc -l)" -eq 0 ]; then open=1; else open=0; fi
  fi
  if [ $open -eq 0 ]; then
    xargs cat < "$work/group" | convoy-put "cas/m1/stage-0/part-$p" 2>/dev/null
    rm -f "$work/group"; p=$((p + 1))
  fi
done
if [ -f "$work/group" ]; then
  xargs cat < "$work/group" | convoy-put "cas/m1/stage-0/part-$p" 2>/dev/null
  rm -f "$work/group"; p=$((p + 1))
fi
parts=$p
ok "stage 0: 64 files in $parts partitions (f31 shares one with f32)"

# --- 4. the three plans ---------------------------------------------------------------
# grep exits 1 when a partition has no matching line; that is an empty output, not a failed
# partition, and the compiled stage says so (annotations.yaml, grep exit_ok).
map_try() {   # map_try <plan> <stage command between convoy-get and convoy-put>; fails if a partition does
  seq 0 $((parts - 1)) | xargs -P 8 -I '{}' sh -o pipefail -c '
    convoy-get "cas/m1/stage-0/part-$1" | '"$2"' | convoy-put "cas/m1/'"$1"'/stage-1/part-$1" 2>/dev/null
  ' sh '{}'
}
map() { map_try "$@" || stop "plan $1: a map partition failed"; }
G='{ grep err || [ $? -eq 1 ]; }'

map A "$G | sort"
convoy-get-all "cas/m1/A/stage-1/" --as-files "$work/A" &&
  sh -o pipefail -c "sort -m '$work/A'/part-* | uniq -c | convoy-put cas/m1/A/stage-2/out 2>/dev/null"
convoy-get cas/m1/A/stage-2/out > "$work/out/A.counts"

map B "$G | sort | uniq -c"
convoy-get-all "cas/m1/B/stage-1/" --as-files "$work/B" &&
  sh -o pipefail -c "convoy-merge-sum-by-key '$work/B'/part-* | convoy-put cas/m1/B/stage-2/out 2>/dev/null"
convoy-get cas/m1/B/stage-2/out > "$work/out/B.counts"

map C "$G"
convoy-get-all "cas/m1/C/stage-1/" > "$work/out/C.grep"

for plan in A B; do
  if cmp -s "$work/out/ref.counts" "$work/out/$plan.counts"; then
    ok "plan $plan: byte-identical to GNU grep | sort | uniq -c ($(wc -l < "$work/out/ref.counts") lines, sha256 $(sha256sum < "$work/out/ref.counts" | cut -c1-12))"
  else
    fail "plan $plan differs from the reference:"; diff "$work/out/ref.counts" "$work/out/$plan.counts" | head -n 20 >&2
  fi
done
if cmp -s "$work/out/ref.grep" "$work/out/C.grep"; then
  ok "plan C: concat merge byte-identical to GNU grep ($(wc -l < "$work/out/ref.grep") lines)"
else
  fail "plan C differs from the reference"
fi

# --- 5. the helpers' guarantees -------------------------------------------------------
# Partition order is numeric: part-2 before part-10.
for i in 10 2 1; do printf '%s\n' "$i" | convoy-put "cas/m1/order/part-$i" 2>/dev/null; done
[ "$(convoy-get-all cas/m1/order/part- | tr '\n' ' ')" = "1 2 10 " ] && ok "convoy-get-all reads partitions in numeric order" ||
  fail "convoy-get-all order is not numeric"

# Small outputs are inlined in their ref, up to CONVOY_INLINE_MAX bytes (default 262144).
head -c 262144 /dev/zero | convoy-put cas/m1/at-limit 2>/dev/null
head -c 262145 /dev/zero | convoy-put cas/m1/over-limit 2>/dev/null
if [ "$(head -n 1 "$CONVOY_STORE/refs/cas/m1/at-limit" | cut -d ' ' -f 3)" = inline ] &&
   [ -z "$(head -n 1 "$CONVOY_STORE/refs/cas/m1/over-limit" | cut -d ' ' -f 3)" ] &&
   [ "$(convoy-get cas/m1/at-limit | wc -c)" -eq 262144 ] && [ "$(convoy-get cas/m1/over-limit | wc -c)" -eq 262145 ]; then
  ok "256 KiB is inlined in the ref, one byte more is a blob, and both read back whole"
else fail "the inline limit is not at 262144 bytes"; fi

# Reading an inlined artifact is one request, a blob two: plan A read stage 0, all inlined.
reads=$(awk -F '\t' '$1 == "get" && $2 ~ /^cas\/m1\/stage-0\// { n++; r += $4; if ($6 != "inline") b++ } END { print n + 0, r + 0, b + 0 }' "$CONVOY_METER")
read -r gets requests blobs_read <<EOF
$reads
EOF
[ "$gets" -gt 0 ] && [ "$requests" -eq "$gets" ] && [ "$blobs_read" -eq 0 ] && ok "meter: $gets reads of inlined partitions cost $requests requests, one each" ||
  fail "meter: reads of stage 0 were $gets gets for $requests requests, $blobs_read not inlined"

# The same plan with inlining off writes and reads blobs, and still matches GNU.
CONVOY_INLINE_MAX=0 map A0 "$G | sort"
CONVOY_INLINE_MAX=0 convoy-get-all "cas/m1/A0/stage-1/" --as-files "$work/A0"
sort -m "$work/A0"/part-* | uniq -c | CONVOY_INLINE_MAX=0 convoy-put cas/m1/A0/stage-2/out 2>/dev/null
convoy-get cas/m1/A0/stage-2/out | cmp -s - "$work/out/ref.counts" && [ -z "$(cut -d ' ' -f 3 "$CONVOY_STORE/refs/cas/m1/A0/stage-2/out")" ] &&
  ok "plan A with inlining off (CONVOY_INLINE_MAX=0) reads and writes blobs, still byte-identical" ||
  fail "plan A with inlining off differs from the reference"

# The same content is stored once as a blob.
blobs=$(ls "$CONVOY_STORE/blobs/sha256" | wc -l)
convoy-get cas/m1/over-limit | convoy-put cas/m1/copy-of-over-limit 2>/dev/null
[ "$(ls "$CONVOY_STORE/blobs/sha256" | wc -l)" -eq "$blobs" ] && ok "equal content is deduplicated by content id" ||
  fail "a second put of equal content stored a second blob"

# Metering counts every byte that stage 0 wrote.
in_bytes=$(cat "$work/in"/*.log | wc -c)
metered=$(awk -F '\t' '$1 == "put" && $2 ~ /^cas\/m1\/stage-0\// { b += $3; r += $4 } END { print b + 0, r + 0 }' "$CONVOY_METER")
[ "${metered% *}" -eq "$in_bytes" ] && ok "meter: stage 0 put ${metered% *} bytes in ${metered#* } requests ($parts partitions, inlined)" ||
  fail "meter counted ${metered% *} bytes for stage 0, the input is $in_bytes"

# A damaged artifact is refused, not read: an inlined one and a blob.
printf 'x' >> "$CONVOY_STORE/refs/cas/m1/A/stage-2/out"
set +e; convoy-get cas/m1/A/stage-2/out > /dev/null 2>&1; rc=$?; set -e
[ $rc -eq 65 ] && ok "a damaged inlined artifact is refused with exit 65" || fail "convoy-get of a damaged inlined artifact exited $rc, not 65"
victim=$(cut -d ' ' -f 1 "$CONVOY_STORE/refs/cas/m1/over-limit"); victim=${victim#sha256:}
chmod u+w "$CONVOY_STORE/blobs/sha256/$victim"
printf 'x' >> "$CONVOY_STORE/blobs/sha256/$victim"
set +e; convoy-get cas/m1/over-limit > /dev/null 2>&1; rc=$?; set -e
[ $rc -eq 65 ] && ok "a damaged blob is refused with exit 65" || fail "convoy-get of a damaged blob exited $rc, not 65"
set +e; convoy-get cas/m1/nothing-here > /dev/null 2>&1; rc=$?; set -e
[ $rc -eq 66 ] && ok "a missing artifact exits 66" || fail "convoy-get of a missing key exited $rc, not 66"

# sum-by-key refuses what it cannot merge, and prints wide counts as GNU uniq -c does.
printf '      2 b\n      1 a\n' > "$work/unsorted"
set +e; convoy-merge-sum-by-key "$work/unsorted" > /dev/null 2>&1; rc=$?; set -e
[ $rc -eq 65 ] && ok "sum-by-key refuses an unsorted partial (65)" || fail "sum-by-key on an unsorted partial exited $rc"
printf 'not a count\n' > "$work/garbage"
set +e; convoy-merge-sum-by-key "$work/garbage" > /dev/null 2>&1; rc=$?; set -e
[ $rc -eq 65 ] && ok "sum-by-key refuses a line that is not <count> <line> (65)" || fail "sum-by-key on garbage exited $rc"
printf '9999999 x\n' > "$work/w1"; printf '      1 x\n' > "$work/w2"
[ "$(convoy-merge-sum-by-key "$work/w1" "$work/w2")" = "10000000 x" ] && ok "sum-by-key widens counts past seven digits like uniq -c" ||
  fail "sum-by-key formats a count of 10000000 differently from uniq -c"

# --- 6. the annotation database's stateless claims ---------------------------------------
# A stateless entry claims f(concat(parts)) == concat(f(parts)). Check that claim for every
# stateless command (and the stateless subset of each pattern command) the environment has,
# over the same partitions: map the command, concatenate, compare with the command over the
# whole input. A command the environment lacks is skipped and named.
claims='grep|{ grep err || [ $? -eq 1 ]; }
grep -E|{ grep -E "err|warn" || [ $? -eq 1 ]; }
tr|tr a-z A-Z
cut|cut -c 2-9
fold|fold -w 7
expand|expand -t 3
unexpand|unexpand -a
iconv|iconv -f ISO-8859-1 -t UTF-8
strings|strings
rev|rev
colrm|colrm 3 6
sed|sed s/err/ERR/g
awk|awk "NF > 1"'
held=0; skipped=; bothfail=
while IFS='|' read -r name cmd; do
  tool=${name%% *}
  if ! command -v "$tool" > /dev/null 2>&1; then skipped="$skipped $tool"; continue; fi
  plan=S-$(printf '%s' "$name" | tr -c 'A-Za-z0-9' '-')
  if ! sh -o pipefail -c "cat '$work/in'/*.log | $cmd" > "$work/out/$plan.ref" 2> "$work/out/$plan.err"; then
    # The command fails on this input as a whole; the claim then is that the plan fails too.
    if map_try "$plan" "$cmd" 2> /dev/null; then
      fail "stateless $name: fails over the whole input ($(head -n 1 "$work/out/$plan.err")) but every partition succeeded"
    else bothfail="$bothfail $tool"; fi
    continue
  fi
  map "$plan" "$cmd"
  convoy-get-all "cas/m1/$plan/stage-1/" > "$work/out/$plan.got"
  if cmp -s "$work/out/$plan.ref" "$work/out/$plan.got"; then held=$((held + 1))
  else fail "stateless $name: f(concat(parts)) differs from concat(f(parts))"; fi
done <<EOF
$claims
EOF
ok "stateless claims hold for $held commands${skipped:+ (not in this environment:$skipped)}"
[ -z "$bothfail" ] || ok "stateless claims hold as failures for$bothfail: the command fails over the whole input and the plan fails too"

# --- 7. the sum and offset-renumber merges ---------------------------------------------
# wc and grep -c count per partition and the counts are added (sum); nl numbers each partition
# from where the one before it stopped (offset-renumber), reading stage 0's partitions.
summed=0
while IFS= read -r cmd; do
  plan=W-$(printf '%s' "$cmd" | tr -c 'A-Za-z0-9' '-')
  sh -o pipefail -c "cat '$work/in'/*.log | $cmd" > "$work/out/$plan.ref"
  map "$plan" "$cmd"
  convoy-get-all "cas/m1/$plan/stage-1/" --as-files "$work/$plan"
  convoy-merge-sum "$work/$plan"/part-* > "$work/out/$plan.got"
  if cmp -s "$work/out/$plan.ref" "$work/out/$plan.got"; then summed=$((summed + 1))
  else fail "sum: $cmd per partition, summed, gives $(cat "$work/out/$plan.got"), GNU gives $(cat "$work/out/$plan.ref")"; fi
done <<'EOF'
wc
wc -l
wc -w
wc -c
wc -lw
{ grep -c err || [ $? -eq 1 ]; }
EOF
[ $summed -eq 6 ] && ok "sum: wc (4 forms), wc -lw and grep -c, summed over $parts partitions, byte-identical to GNU ($summed of 6)"

convoy-get-all "cas/m1/stage-0/" --as-files "$work/nl"
numbered=0
while IFS= read -r opts; do
  # shellcheck disable=SC2086
  cat "$work/in"/*.log | nl $opts > "$work/out/nl.ref"
  # shellcheck disable=SC2086
  convoy-merge-renumber $opts -- "$work/nl"/part-* > "$work/out/nl.got"
  if cmp -s "$work/out/nl.ref" "$work/out/nl.got"; then numbered=$((numbered + 1))
  else fail "offset-renumber: nl $opts differs from GNU nl over the concatenation"; fi
done <<'EOF'

-b a
-b a -v 5 -i 3
-b perr -w 3 -s :
-n rz -w 8
EOF
[ $numbered -eq 5 ] && ok "offset-renumber: nl with 5 option sets over $parts partitions, byte-identical to GNU ($numbered of 5)"

printf 'a\n\\:\\:\nb\n' > "$work/delim"
set +e; convoy-merge-renumber -- "$work/delim" > /dev/null 2>&1; rc=$?; set -e
[ $rc -eq 65 ] && ok "offset-renumber refuses a section delimiter, where nl resets its numbering (65)" ||
  fail "offset-renumber on a section delimiter exited $rc, not 65"
set +e; convoy-merge-renumber -l 2 -- "$work/nl/part-0" > /dev/null 2>&1; rc=$?; set -e
[ $rc -eq 64 ] && ok "offset-renumber refuses -l, which joins blank lines across partition edges (64)" ||
  fail "offset-renumber -l exited $rc, not 64"
printf '      1       2\n' > "$work/c2"; printf '      1\n' > "$work/c1"
set +e; convoy-merge-sum "$work/c2" "$work/c1" > /dev/null 2>&1; rc=$?; set -e
[ $rc -eq 65 ] && ok "sum refuses count lines with different columns (65)" || fail "sum on mixed columns exited $rc"
printf '9999999 1\n' > "$work/c3"; printf '1 1\n' > "$work/c4"
[ "$(convoy-merge-sum "$work/c3" "$work/c4")" = "10000000       2" ] && ok "sum widens counts past seven digits like wc" ||
  fail "sum formats 10000000 differently from wc"

if [ $failed -ne 0 ]; then echo "work directory kept: $work" >&2; exit 1; fi
[ $# -ge 1 ] || rm -rf "$work"
echo "M1 exit test passed"
