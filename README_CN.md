# triton-inference-server-mars

[English](README.md)

## 1. 概述

Triton Inference Server 是开源的推理服务软件。核心特性：

1. 以文件系统模型仓库管理模型。
2. 经 HTTP/REST 与 gRPC（KServe v2 协议）接收推理请求。
3. 按模型级调度器（含动态批处理）将请求路由至对应深度学习框架后端。

本仓库为它在 Mars HTHPCC 上的移植，交付形态为**评估 + 定界 + 最小有用子集**：

1. CPU 服务端层（模型仓库/调度/HTTP 协议/指标）自上游 main 源码在完全离线
   真卡环境构建。
2. 端到端 minimal 后端验证。
3. GPU 推理后端位于独立上游仓库；集成路线见 AGENTS.md §7。

> 上游源：[triton-inference-server/server](https://github.com/triton-inference-server/server)（BSD-3-Clause）。
> 版本线与发布标识（含 SDK 版本）见 [AGENTS.md](AGENTS.md) 与 tags。

### 版本

| 分支 | 版本 | 特性要点 |
|---|---|---|
| `main` | 2.77.0 snapshot | CPU 服务端层 + KServe v2 HTTP + minimal 后端 e2e；上游源码零改动 |

## 2. 特性

**支持**（本仓交付的 Mars 最小有用子集——CPU 服务端层，自上游 main 源码构建）：

1. 模型仓库管理（文件系统布局、仓库索引端点）
2. KServe v2 HTTP 前端：health/ready、模型元数据、推理、服务端索引
3. 模型级调度 + 动态批处理配置面
4. 后端 C API（minimal 示例后端证明扩展面）
5. 指标构建面（Prometheus-cpp 已编译入；端点探测 ⏳）
6. 离线构建编排：insteadOf git 镜像 + `TRITON_REPO_ORGANIZATION=file://`（上游源码零改动）

**不支持 / 已知限制**（本构建配置有意收窄；细节见 AGENTS.md §7）：

1. GPU 核心面在本子集中关闭（`TRITON_ENABLE_GPU=OFF`；GPU 能力按上游设计随
   后端承载）；子集构建中 gRPC 前端关闭
2. 无预置 GPU 推理后端（独立上游仓库；集成路线见 AGENTS.md §7：ORT 后端优先、
   python 后端 + torch-mars、vLLM 后端）
3. TensorRT 后端：死路（NVIDIA 专有运行时，未评估）

## 3. 功能

核心能力：Mars HTHPCC 上的模型服务编排（仓库 + 调度 + 协议 + 指标）；经
Backend C API 的后端扩展面。

**测试覆盖**（真机验证；四态清单见 [mars/reports/](mars/reports/)，可经
[mars/tests/run_all.sh](mars/tests/run_all.sh) 复现）：

1. 服务 API（KServe v2 HTTP 门禁探测面）：**6/6 = 100%**（/v2/health/ready、
   /v2/models/<m>/infer 带输出断言、模型元数据、/v2/repository/index、
   /v2 服务端索引、仓库加载）；gRPC 端点/指标端点/GPU 后端 ⏳（不计入分母）。
2. 算子/CLI/Web：本交付不涉及的类别（服务层子集；无自有算子面、无 CLI 工具、
   无 Web UI）。

## 4. 提示词

```text
Port Triton Inference Server to Mars HTHPCC.
Build: mars/setup_offline_env.sh + mars/build_tritonserver.sh (offline mirrors).
Verify: bash mars/tests/run_all.sh  (verify_e2e: server -> model -> KServe v2 infer)
```

完整提示词与约束：AGENTS.md §4（构建编排）与 mars/BUNDLE.md（离线依赖清单）。

## 5. 编译

```bash
bash mars/setup_offline_env.sh     # cmake/boost/openssl 工具链
bash mars/build_tritonserver.sh    # 服务端核心 + HTTP 前端 + minimal 后端
```

细节（离线镜像机制、环境变量、16 项构建踩坑）：AGENTS.md §4–§5。

## 6. 验证

```bash
bash mars/tests/run_all.sh
```

细节：[mars/tests/run_all.sh](mars/tests/run_all.sh) 在 flock GPU 纪律下封装
`mars/verify_e2e.sh`（启动 → 模型加载 → KServe v2 HTTP 推理断言 → 端点检查 →
干净退出）。

## 7. 运行（Demo）

```bash
# 服务端 + minimal 模型仓库（verify_e2e.sh 即端到端执行此流程）：
tritonserver --model-repository=mars/model_repository \
  --backend-directory=<install>/backends --http-port=8000
curl -X POST -H 'Content-Type: application/json' \
  -d '{"inputs":[{"name":"IN0","datatype":"INT32","shape":[4],"data":[7,8,9,10]}]}' \
  http://localhost:8000/v2/models/minimal_nonbatching/infer
```

## 8. Requirements

- 硬件：任意 Linux x86_64 构建主机（服务层子集为纯 CPU）；验证使用真卡机器
- 软件门槛：gcc/g++ ≥ 11（C++20）、make、python3 ≥ 3.8、git；离线依赖包按
  mars/BUNDLE.md（cmake 3.31.10 / boost 1.89 / openssl 3.0.18 / grpc+子模块
  镜像 / libevent / prometheus-cpp / pybind11 / rapidjson / 伴生仓快照 /
  cp310 wheelhouse）
- 关键依赖：

| 依赖 | 版本 | 说明 |
|---|---|---|
| gcc/g++ | ≥ 11 | C++20；11.4 已验证 |
| cmake | 3.31.10 | 离线包 |
| boost 头文件 | 1.89 | 仅头文件用法 |
| openssl | 3.0.18 | 静态库 |

依赖清单：mars/BUNDLE.md。

## 9. Release 情况

- Tag `v2.77.0` + GitHub Release；Releases 页：
  https://github.com/mzyuan-metax/triton-inference-server-mars/releases
- 许可：BSD-3-Clause（上游 Triton Inference Server）。

## Disclaimer / 免责声明

本仓库代码基于上游开源项目适配修改，仅供研究测试使用。运行产生的任何系统异常、GPU 硬件损坏、数据丢失等风险，均由使用者自行承担，仓库维护者不承担相关责任。使用即表示同意本声明。联系邮箱：labelnet@foxmail.com。

The code in this repository is adapted from upstream open-source projects for research and testing only. Users shall bear all risks including system exceptions, GPU hardware damage, data loss, etc. The maintainers are not liable for any damages. By using this code, you agree to this disclaimer. Contact: labelnet@foxmail.com.
