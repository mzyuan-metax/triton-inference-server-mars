[中文版](README_CN.md)

# triton-inference-server-mars

## 1. Overview

Triton Inference Server is an open-source inference serving software. Key
characteristics:

1. Models are managed in a filesystem model repository.
2. Inference requests arrive over HTTP/REST and gRPC (KServe v2 protocol).
3. A per-model scheduler (with dynamic batching) routes requests to the
   corresponding deep-learning framework backend.

This repository is its port to Mars HTHPCC as an **evaluation + bounding +
minimal-useful-subset** delivery:

1. The CPU server layer (model repository / scheduling / HTTP protocol /
   metrics) built from upstream main source in a fully offline real-card
   environment.
2. An end-to-end minimal-backend verification.
3. GPU inference backends live in separate upstream repositories; the
   integration route is documented in AGENTS.md §7.

> Upstream source: [triton-inference-server/server](https://github.com/triton-inference-server/server) (BSD-3-Clause).
> Version line and release identifiers (incl. SDK version) live in
> [AGENTS.md](AGENTS.md) and tags.

### Versions

| Branch | Version | Highlights |
|---|---|---|
| `main` | 2.77.0 snapshot | CPU server layer + KServe v2 HTTP + minimal backend e2e; zero upstream source changes |

## 2. Features

**Supported**:
- Model repository management (filesystem layout, repository index endpoint)
- KServe v2 HTTP frontend: health/ready, model metadata, inference, server index
- Per-model scheduling + dynamic batching configuration surface
- Backend C API (minimal example backend proves the extension surface)
- Metrics build surface (Prometheus-cpp compiled in; endpoint probing ⏳)
- Offline build orchestration: insteadOf git mirrors + `TRITON_REPO_ORGANIZATION=file://`
  (zero upstream source changes)

**Not supported / known limitations** (AGENTS.md §7):
- GPU core面 disabled in this subset (`TRITON_ENABLE_GPU=OFF`; GPU capability
  rides on backends by upstream design); gRPC frontend off in the subset build
- No preset GPU inference backends (separate upstream repos; integration route
  in AGENTS.md §7: ORT backend first, python backend + torch-mars, vLLM backend)
- TensorRT backend: dead end (NVIDIA proprietary runtime, not evaluated)

## 3. Functionality

Core capabilities: model serving orchestration (repository + scheduling +
protocol + metrics) on Mars HTHPCC; backend extension surface via Backend C
API.

**Test coverage** (real-machine verified; four-state list in
[mars/reports/](mars/reports/), reproducible via
[mars/tests/run_all.sh](mars/tests/run_all.sh)):

- Service API (KServe v2 HTTP gate-probed surface): **6/6 = 100%**
  (/v2/health/ready, /v2/models/<m>/infer with output assertion, model
  metadata, /v2/repository/index, /v2 server index, repository load);
  gRPC endpoints / metrics endpoint / GPU backends ⏳ (excluded from
  denominator).
- Operators / CLI / Web: not applicable categories for this delivery
  (server-layer subset; no operator surface of its own, no CLI tooling, no
  web UI).

## 4. Prompt

```text
Port Triton Inference Server to Mars HTHPCC.
Build: mars/setup_offline_env.sh + mars/build_tritonserver.sh (offline mirrors).
Verify: bash mars/tests/run_all.sh  (verify_e2e: server -> model -> KServe v2 infer)
```

Full prompt and constraints: AGENTS.md §4 (build orchestration) and
mars/BUNDLE.md (offline dependency manifest).

## 5. Build

```bash
bash mars/setup_offline_env.sh     # cmake/boost/openssl toolchain
bash mars/build_tritonserver.sh    # server core + HTTP frontend + minimal backend
```

Details (offline mirror mechanism, env vars, 16 build pitfalls):
AGENTS.md §4–§5.

## 6. Verify

```bash
bash mars/tests/run_all.sh
```

Details: [mars/tests/run_all.sh](mars/tests/run_all.sh) wraps
`mars/verify_e2e.sh` (start → model load → KServe v2 HTTP infer assertion →
endpoint checks → clean exit) under flock GPU discipline.

## 7. Run (Demo)

```bash
# server + minimal model repository (verify_e2e.sh does this end-to-end):
tritonserver --model-repository=mars/model_repository \
  --backend-directory=<install>/backends --http-port=8000
curl -X POST -H 'Content-Type: application/json' \
  -d '{"inputs":[{"name":"IN0","datatype":"INT32","shape":[4],"data":[7,8,9,10]}]}' \
  http://localhost:8000/v2/models/minimal_nonbatching/infer
```

## 8. Requirements

- Hardware: any Linux x86_64 build host (server-layer subset is CPU-only);
  real-card machines used for verification
- Software floor: gcc/g++ ≥ 11 (C++20), make, python3 ≥ 3.8, git; offline
  bundle per mars/BUNDLE.md (cmake 3.31.10 / boost 1.89 / openssl 3.0.18 /
  grpc+submodules mirror / libevent / prometheus-cpp / pybind11 / rapidjson /
  companion-repo snapshots / cp310 wheelhouse)
- Key dependencies:

| Dependency | Version | Notes |
|---|---|---|
| gcc/g++ | ≥ 11 | C++20; 11.4 verified |
| cmake | 3.31.10 | offline bundle |
| boost headers | 1.89 | header-only usage |
| openssl | 3.0.18 | static libs |

Dependency manifest: mars/BUNDLE.md.

## 9. Release

- Tag `v2.77.0` + GitHub Release; Releases page:
  https://github.com/mzyuan-metax/triton-inference-server-mars/releases
- License: BSD-3-Clause (upstream Triton Inference Server).

## Disclaimer

本仓库代码基于上游开源项目适配修改，仅供研究测试使用。运行产生的任何系统异常、GPU 硬件损坏、数据丢失等风险，均由使用者自行承担，仓库维护者不承担相关责任。使用即表示同意本声明。联系邮箱：labelnet@foxmail.com。

The code in this repository is adapted from upstream open-source projects for research and testing only. Users shall bear all risks including system exceptions, GPU hardware damage, data loss, etc. The maintainers are not liable for any damages. By using this code, you agree to this disclaimer. Contact: labelnet@foxmail.com.
