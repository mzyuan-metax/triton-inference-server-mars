#!/usr/bin/env bash
# End-to-end verification of the Mars-built Triton serving stack (CPU path):
#   server start -> model repository load -> KServe v2 HTTP infer via the
#   "minimal" example backend -> metadata/repository endpoints -> clean stop.
#
# Prerequisites: mars/build_tritonserver.sh completed.
set -euo pipefail

W=${TRITON_WORK:-$HOME/tritonserver-mars}
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
PORT=${TRITON_VERIFY_PORT:-8100}
MODEL_REPO="$REPO/mars/model_repository"

# Locate build artifacts (install tree first, build tree as fallback).
SERVER_BIN=$(find "$W/install/triton" "$W/build" -name tritonserver -type f 2>/dev/null | head -1)
BACKEND_LIB=$(find "$W/build-minimal" "$W/install" -name 'libtriton_minimal.so' 2>/dev/null | head -1)
[ -n "$SERVER_BIN" ] || { echo "verify_e2e: tritonserver not found — run build first"; exit 1; }
[ -n "$BACKEND_LIB" ] || { echo "verify_e2e: libtriton_minimal.so not found"; exit 1; }
# Backend search layout: <backend-directory>/<backend-name>/libtriton_<name>.so
# (same convention as the installed backends/ tree). Stage it.
BACKEND_DIR="$W/verify-backends"
mkdir -p "$BACKEND_DIR/minimal"
ln -sf "$BACKEND_LIB" "$BACKEND_DIR/minimal/libtriton_minimal.so"

# Runtime library paths: third-party install dirs (libevent/libevhtp/prometheus
# may be shared) + the triton install lib dir.
LIBPATHS=""
for d in "$W"/install/triton/lib "$W"/install/triton/lib64 \
         "$W"/install/b64/lib \
         "$W"/build-minimal \
         "$W"/build/third-party/*/lib "$W"/build/third-party/*/lib64 \
         "$W"/build/triton-server/src; do
  [ -d "$d" ] && LIBPATHS="${LIBPATHS:+$LIBPATHS:}$d"
done
export LD_LIBRARY_PATH="${LIBPATHS}:${LD_LIBRARY_PATH:-}"

# Note: no --grpc-port — the subset build has TRITON_ENABLE_GRPC=OFF and the
# option is not registered (unrecognized-option error). Metrics uses its
# default port.
"$SERVER_BIN" --id mars-verify \
  --model-repository="$MODEL_REPO" \
  --backend-directory="$BACKEND_DIR" \
  --http-port "$PORT" \
  > "$W/verify-server.log" 2>&1 &
SRV_PID=$!
trap 'kill $SRV_PID 2>/dev/null || true' EXIT

code=000
for i in $(seq 1 30); do
  code=$(curl -s -o /dev/null -w '%{http_code}' "http://localhost:$PORT/v2/health/ready" || true)
  [ "$code" = "200" ] && break
  sleep 1
done
if [ "$code" != "200" ]; then
  echo "verify_e2e: server not ready (last http=$code)"
  tail -20 "$W/verify-server.log"
  exit 1
fi
echo "verify_e2e: server ready (model loaded)"

# KServe v2 inference: minimal backend echoes IN0 (INT32[4]) to OUT0.
resp=$(curl -s -X POST -H 'Content-Type: application/json' \
  -d '{"inputs":[{"name":"IN0","shape":[4],"datatype":"INT32","data":[7,8,9,10]}]}' \
  "http://localhost:$PORT/v2/models/minimal_nonbatching/infer")
echo "$resp" | python3 -c 'import json,sys; r=json.load(sys.stdin); d=r["outputs"][0]["data"]; assert d==[7,8,9,10], d; print("verify_e2e: infer OK ->", d)'

# Model metadata + repository index + server metadata endpoints.
curl -sf "http://localhost:$PORT/v2/models/minimal_nonbatching" > /dev/null \
  && echo "verify_e2e: model metadata OK"
curl -sf -X POST "http://localhost:$PORT/v2/repository/index" > /dev/null \
  && echo "verify_e2e: repository-index OK"
curl -sf "http://localhost:$PORT/v2" > /dev/null \
  && echo "verify_e2e: server metadata OK"

echo "verify_e2e: ALL OK"