#!/usr/bin/env bash
#
# mayhem/test.sh — RUN this repo's OWN functional test suite (already built by mayhem/build.sh).
# exit 0 = pass. EDIT per repo. PATCH-grade oracle: after an agent patches the source, the grader
# rebuilds (build.sh) then runs this. DELETE this file if the repo has no meaningful tests.
#
# IMPORTANT:
#  * Must assert BEHAVIOR/OUTPUT, not just exit status. The oracle has to check asserted values /
#    golden-output diffs / known-answer results — so a PATCH that "fixes" a bug by making the program
#    exit(0) (or any no-op) FAILS here. Running inputs and checking only "exit 0 / didn't crash" is
#    NOT a functional test (it's trivially reward-hackable) — use the project's real assertion suite.
#  * Do NOT build here — mayhem/build.sh already compiled the test suite (with the project's normal
#    flags). This script only RUNS the pre-built tests and reports counts. If the test runner is
#    missing, that's a build.sh bug — fail loudly rather than silently rebuilding.
#  * REQUIRED OUTPUT — a CTRF (https://ctrf.io) summary so Mayhem/the PATCH grader reads the counts:
#      - writes a CTRF JSON report to ${CTRF_REPORT:-$SRC/ctrf-report.json}, and
#      - prints a one-line `CTRF {...}` marker to stdout (same JSON, compact).
#    Only `results.summary` (with tests/passed/failed/pending/skipped/other) is required.
#    Use the emit_ctrf helper below; it computes tests = passed+failed+skipped and sets the exit
#    code (0 iff failed==0). Map your framework's output to passed/failed/skipped.
set -uo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${MAYHEM_JOBS:=$(nproc)}"   # build parallelism; env-overridable, falls back to nproc (use -j"$MAYHEM_JOBS")
cd "$SRC"

# emit_ctrf <tool> <passed> <failed> [skipped] [pending] [other]
# Writes a CTRF report (file + stdout `CTRF {...}` marker) and returns non-zero iff failed>0.
emit_ctrf() {
  local tool="$1" passed="$2" failed="$3" skipped="${4:-0}" pending="${5:-0}" other="${6:-0}"
  local tests=$(( passed + failed + skipped + pending + other ))
  cat > "${CTRF_REPORT:-$SRC/ctrf-report.json}" <<JSON
{
  "results": {
    "tool": { "name": "$tool" },
    "summary": {
      "tests": $tests,
      "passed": $passed,
      "failed": $failed,
      "pending": $pending,
      "skipped": $skipped,
      "other": $other
    }
  }
}
JSON
  printf 'CTRF {"results":{"tool":{"name":"%s"},"summary":{"tests":%d,"passed":%d,"failed":%d,"pending":%d,"skipped":%d,"other":%d}}}\n' \
    "$tool" "$tests" "$passed" "$failed" "$pending" "$skipped" "$other"
  [ "$failed" -eq 0 ]
}

# Upstream's own unit tests (tests/test_{gdb_protocol,rp9_manifest,scp_reader,whdload_icon,lzx_archive}.sh),
# built by build.sh with normal flags into mayhem/out/tests. Each asserts known answers internally
# (assert()/require()/CHECK()); the ones that print a success line must also print exactly it, and
# the LZX test must report every member of both archives matching its SHA-256 manifest.
T="$SRC/mayhem/out/tests"
for t in gdb_protocol_test rp9_manifest_test scp_reader_test whdload_icon_test zz9000_sdk_ts_test lzx_archive_test; do
  [ -x "$T/$t" ] || { echo "test.sh: $T/$t missing — build.sh did not build it" >&2; exit 2; }
done
passed=0 failed=0
check() { # name expected-output-line-or-empty command...
  local name=$1 want=$2; shift 2
  local out rc
  out=$("$@" 2>&1); rc=$?
  if [ $rc -eq 0 ] && { [ -z "$want" ] || grep -qxF "$want" <<<"$out"; }; then
    echo "PASS $name"; passed=$((passed+1))
  else
    echo "FAIL $name (rc=$rc)"; printf '%s\n' "$out" | tail -20; failed=$((failed+1))
  fi
}
check gdb_protocol "GDB protocol tests passed" "$T/gdb_protocol_test"
check rp9_manifest "" "$T/rp9_manifest_test"
check scp_reader "" "$T/scp_reader_test"
check whdload_icon "WHDLoad icon tests passed" "$T/whdload_icon_test"
check zz9000_sdk_ts "" "$T/zz9000_sdk_ts_test"
check lzx_archive "lzx archive test: 11 members in 2 archive(s) match" \
  "$T/lzx_archive_test" "$SRC/tests/data/lzx/originals.sha256" "1990-10-27 18:03:09" \
  "$SRC/tests/data/lzx/l1.lzx" "$SRC/tests/data/lzx/l3.lzx"
emit_ctrf "amiberry-unit-tests" "$passed" "$failed" 0
