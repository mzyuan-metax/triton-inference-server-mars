# triton-inference-server-mars

## 概述

Triton Inference Server 是开源的推理服务软件：以文件系统模型仓库管理模型，经 HTTP/REST
与 GRPC（KServe v2 协议）接收推理请求，按模型级调度器（含动态批处理）将请求路由至对应
深度学习框架后端执行推理，支持多框架接入、并发模型执行、ensemble/BLS 模型编排与指标监控。

> 上游源：[triton-inference-server/server](https://github.com/triton-inference-server/server)（BSD-3-Clause）。
> **Mars 版本**：`triton-inference-server2.77.0-hpcc3.10.2.6`——
> 本仓发布版本标识；其余版本线信息见 tags 与 [AGENTS.md](AGENTS.md)。

## 特性

**支持**（本仓交付的 Mars 最小有用子集——CPU 服务端层，自上游 main 源码构建）：

- 模型仓库管理（文件系统仓库、版本发现、模型管理 API、仓库索引/控制模式）
- KServe v2 HTTP/REST 推理协议（infer / stream-infer / metadata / repository / health）
- 模型级调度器：动态批处理（preferred batch size / 队列延迟）、并发模型实例
- 后端框架接口（Backend C API）+ minimal 示例后端端到端验证（请求→调度→后端→响应全链路）
- Prometheus 指标端点（请求成功/失败、执行计数、队列/计算时延；CPU 侧指标）
- 系统共享内存、响应缓存、速率限制、统计与日志等核心服务面
- 上游完整源码树保留（docs/qa/tools/deploy 等），供后端扩展与协议参考

**不支持 / 已知限制**（本构建配置有意收窄；细节与路线见 AGENTS.md）：

- GPU 核心支持关闭（TRITON_ENABLE_GPU=OFF）：GPU 显存池/GPU 指标/设备级调度不参与本子集
- GRPC 端点关闭（TRITON_ENABLE_GRPC=OFF；HTTP 单协议）
- GPU 指标、分布式追踪、云存储（S3/GCS/Azure）、ensemble、SageMaker/Vertex AI 端点关闭
- GPU 推理后端（ONNX Runtime / PyTorch / vLLM / Python 后端等）为独立上游仓库，不在本仓
  构建范围；Mars 集成路线（ORT 后端经厂商 HPCC 运行时候选路径）见 AGENTS.md「已知限制/边界」

**分支与版本特性**：

| 分支 | 版本 | 特性要点 |
|---|---|---|
| `main` | 2.77.0dev（上游 main 快照） | CPU 服务端最小有用子集：模型仓库+调度+HTTP 协议+指标+minimal 后端 e2e |

## 编译

前置条件：Mars HTHPCC 真机（gcc/g++ ≥ 11、python3、git、make）+ 离线依赖包（cmake/boost/
openssl 源码与三方依赖镜像，布局与来源清单见 [mars/BUNDLE.md](mars/BUNDLE.md)）。

```bash
bash mars/setup_offline_env.sh        # cmake 3.31.10 + boost 头文件 + openssl 静态库
bash mars/build_tritonserver.sh       # 服务端核心 + HTTP 前端 + minimal 示例后端
```

完整构建环境、离线镜像机制与实机注意事项见 [AGENTS.md](AGENTS.md)。

## 验证

```bash
bash mars/verify_e2e.sh
```

测试内容：服务端启动 → minimal 模型仓库加载 → KServe v2 HTTP 推理（INT32[4] 回显断言）→
模型元数据与仓库索引端点 → 干净退出。测试条件：Mars GPU 真机、离线依赖包就位；
服务端层为框架无关的宿主 C++ 代码，验证不依赖 GPU 占用。逐项数据见 AGENTS.md。

## 运行

```bash
# 构建产物（默认工作目录 $HOME/tritonserver-mars）
$HOME/tritonserver-mars/build/src/tritonserver \
    --model-repository=<模型仓库目录> --backend-directory=<后端目录> \
    --http-port 8000 --grpc-port 0 --metrics-port 8002
```

- Demo 案例：minimal 示例后端（backend 仓库 examples/backends/minimal，IN0→OUT0 INT32[4]
  回显）+ 本仓 `mars/model_repository/minimal_nonbatching` 模型配置
- 模型：本子集经任意符合 Backend C API 的后端接入模型；GPU 模型后端（ONNX Runtime 等）
  集成路线见 AGENTS.md
- 指标：`http://localhost:8002/metrics`（Prometheus 格式）

## Release 情况

各版本以 tag 发布；见 [Releases](../../releases) 页。本交付为评估+最小有用子集（C++ 服务端
层，无预编译 wheel 附件；构建产物为 tritonserver 可执行文件与 libtritonserver.so）。
许可与引用：见 [LICENSE](LICENSE)（BSD-3-Clause，上游 NVIDIA 版权保留）。

## Disclaimer / 免责声明

本仓库代码基于上游开源项目适配修改，仅供研究测试使用。运行产生的任何系统异常、GPU 硬件损坏、数据丢失等风险，均由使用者自行承担，仓库维护者不承担相关责任。使用即表示同意本声明。联系邮箱：labelnet@foxmail.com。

The code in this repository is adapted from upstream open-source projects for research and testing only. Users shall bear all risks including system exceptions, GPU hardware damage, data loss, etc. The maintainers are not liable for any damages. By using this code, you agree to this disclaimer. Contact: labelnet@foxmail.com.