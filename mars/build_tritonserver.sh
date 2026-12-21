#!/usr/bin/env bash
# Build triton-inference-server (CPU-only minimal serving subset) from source
# on an offline Mars HTHPCC host.
#
# What this builds:
#   - triton core (libtritonserver) + HTTP frontend (libevhtp) + KServe v2
#     protocol + model repository manager + scheduler/dynamic batcher +
#     Prometheus metrics endpoint, from this repository (server repo).
#   - companion repos (core/common/third_party/backend) are consumed from the
#     offline bundle mirror (mars/BUNDLE.md); third-party C++ dependencies
#     (protobuf/re2/abseil/googletest via the grpc mirror, libevent,
#     libevhtp, prometheus-cpp) are built by the upstream third_party
#     ExternalProject chain with git URLs redirected to local mirrors via
#     mars/gitconfig.offline (GIT_CONFIG_GLOBAL); no upstream source patching.
#   - the "minimal" example backend from the backend repo (e2e vehicle).
#
# GPU note: TRITON_ENABLE_GPU=OFF. The serving layer (this subset) is
# framework-agnostic host C++; inference itself is delegated to backends
# (separate repositories). See AGENTS.md for the backend integration routes.
#
# Prerequisites: run mars/setup_offline_env.sh first.
set -euo pipefail

W=${TRITON_WORK:-$HOME/tritonserver-mars}
BUNDLE=${TRITON_BUNDLE:-$W/bundle}
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

export PATH="$W/tools/cmake-3.31.10-linux-x86_64/bin:$PATH"
export GIT_CONFIG_GLOBAL="$BUNDLE/gitconfig"
export OPENSSL_ROOT_DIR="$W/install/openssl"
export CMAKE_PREFIX_PATH="$W/install/rapidjson"
export BOOST_ROOT="$W/tools/boost_1_89_0"
export PYTHONPATH="$W/tools/pylibs"
export PATH="$W/tools/pybin:$PATH"

JOBS=${TRITON_BUILD_JOBS:-48}

# ---- server (core + frontends) ----
cmake -S "$REPO" -B "$W/build" \
  -DCMAKE_BUILD_TYPE=Release \
  -DTRITON_ENABLE_GPU=OFF \
  -DTRITON_ENABLE_GRPC=OFF \
  -DTRITON_ENABLE_HTTP=ON \
  -DTRITON_ENABLE_METRICS=ON \
  -DTRITON_ENABLE_METRICS_GPU=OFF \
  -DTRITON_ENABLE_METRICS_CPU=ON \
  -DTRITON_ENABLE_TRACING=OFF \
  -DTRITON_ENABLE_ENSEMBLE=OFF \
  -DTRITON_ENABLE_GCS=OFF -DTRITON_ENABLE_S3=OFF -DTRITON_ENABLE_AZURE_STORAGE=OFF \
  -DTRITON_ENABLE_SAGEMAKER=OFF -DTRITON_ENABLE_VERTEX_AI=OFF \
  -DTRITON_ENABLE_NVTX=OFF -DTRITON_ENABLE_ASAN=OFF \
  -DTRITON_ENABLE_LOGGING=ON -DTRITON_ENABLE_STATS=ON \
  -DTRITON_VERSION=$(cat "$REPO/TRITON_VERSION") \
  -DTRITON_REPO_ORGANIZATION="file://$BUNDLE/triton" \
  -DBOOST_ROOT="$W/tools/boost_1_89_0" \
  -DOPENSSL_ROOT_DIR="$OPENSSL_ROOT_DIR" \
  -DCMAKE_INSTALL_PREFIX="$W/install/triton"
cmake --build "$W/build" -j"$JOBS"

# ---- minimal example backend (from backend companion repo) ----
if [ ! -d "$W/src/backend" ]; then
  git clone -q "file://$BUNDLE/triton/backend.git" "$W/src/backend"
fi
cmake -S "$W/src/backend/examples/backends/minimal" -B "$W/build-minimal" \
  -DCMAKE_BUILD_TYPE=Release \
  -DTRITON_ENABLE_GPU=OFF \
  -DTRITON_REPO_ORGANIZATION="file://$BUNDLE/triton" \
  -DBOOST_ROOT="$W/tools/boost_1_89_0" \
  -DOPENSSL_ROOT_DIR="$OPENSSL_ROOT_DIR"
cmake --build "$W/build-minimal" -j"$JOBS"

echo "build_tritonserver: OK"
find "$W/build" -name tritonserver -type f | head -3
find "$W/build" -name 'libtritonserver.so*' | head -3
find "$W/build-minimal" -name 'libtriton_minimal*.so' | head -3