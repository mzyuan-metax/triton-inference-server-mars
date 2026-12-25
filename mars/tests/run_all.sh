#!/usr/bin/env bash
# triton-inference-server-mars functional test runner (one-click wrapper).
# Wraps mars/verify_e2e.sh (server start -> model load -> KServe v2 HTTP
# infer assertion -> endpoint checks -> exit) with flock GPU discipline and
# teardown (precise kill of the server PID; never pkill -f).
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
LOCK="${TS_TEST_LOCK:-/home/test/.gpu-test.lock}"
if [ -z "${TS_TEST_LOCKED:-}" ] && [ -e "$(dirname "$LOCK")" ] && command -v flock >/dev/null 2>&1; then
    export TS_TEST_LOCKED=1
    exec flock -w "${TS_TEST_LOCK_TIMEOUT:-7200}" "$LOCK" bash "$0" "$@"
fi
export HPCC_PATH="${HPCC_PATH:-/opt/hpcc}"
export CUDA_VISIBLE_DEVICES="${TS_TEST_GPU:-1}"
REPORT="${TS_REPORT:-/tmp/triton-server-functional-$(date +%Y%m%d-%H%M%S)-$$.log}"
echo "=== triton-inference-server-mars runner (report: $REPORT) ==="
timeout "${TS_STEP_TIMEOUT:-1800}" bash "$REPO/mars/verify_e2e.sh" 2>&1 | tee "$REPORT" | tail -8
rc=${PIPESTATUS[0]}
echo "SUMLINE verify_e2e rc=$rc" | tee -a "$REPORT"
ht-smi 2>/dev/null | tail -6 | tee -a "$REPORT"
if [ "$rc" -eq 0 ]; then echo "RESULT: ALL PASS"; exit 0; else echo "RESULT: FAILURES PRESENT"; exit 1; fi
