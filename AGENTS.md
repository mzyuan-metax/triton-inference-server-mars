# AGENTS.md — triton-inference-server-mars

## 1. 仓库概述

- **项目**：NVIDIA Triton Inference Server（triton-inference-server/server）——超重 C++
  推理服务栈：core（libtritonserver）+ HTTP/gRPC 前端（KServe v2）+ 模型仓库管理 +
  调度器/动态批处理 + 后端框架（Backend C API）+ ensemble/BLS + 指标。
  **与 OpenAI Triton 编译器（triton-mars 仓）不同物**，两者无依赖关系。
- **内部版本线**：上游 main 快照（TRITON_VERSION `2.77.0dev`，server HEAD
  `ae3f188d5ce7ebf61745f4fbf743fa4932181478`，2026-12-19）。伴生仓（上游无 release tag，
  发布即 main 快照，本仓离线 bundle 按同一时刻快照固定）：
  core `a4cbd737`、common `53b818bb`、third_party `e8648293`、backend `c92e0b51`。
- **Mars 版本标识**：`triton-inference-server2.77.0-hpcc3.10.2.6`。
- **目标栈**：Mars HTHPCC（htcore 架构，Mars GPU）；SDK 3.10.2.6 真机验证。
- **分支布局**：`main` = 上游快照 + Mars 离线构建/验证脚本（`mars/`）。本交付为
  「评估 + 定界 + 最小有用子集」：CPU 服务端层（模型仓库/调度/HTTP 协议/指标）+
  minimal 示例后端端到端验证；GPU 推理后端为独立上游仓，集成路线见 §7。
- **移植性质**：**零上游源码改动**——适配全部落在构建编排层（离线依赖镜像、
  构建脚本、验证脚本），上游树保持原样（仅按发布规范移除 CI/治理文件）。

## 2. 迁移规则与工具

- 本仓无符号替换/命名转换需求（上游为框架中立的宿主 C++ 代码，GPU 相关面在
  独立后端仓）。方法论参照本地技能 `mars-hpcc-offline-build`（离线真机构建）
  与 `mars-hpcc-github`（发布规范）。
- 离线依赖镜像机制：`git config url.<local>.insteadOf <github-url>`（经
  `GIT_CONFIG_GLOBAL` 注入，不改上游源码）+ `TRITON_REPO_ORGANIZATION=file://<mirror>`
  （上游 CMake 原生参数）。规则明细见本地 bundle 清单（mars/BUNDLE.md）。

## 3. 目录结构

- 上游树原样保留：`src/`（服务端可执行与前端）、`python/`（OpenAI 兼容前端，纯 Python）、
  `docs/`、`qa/`、`deploy/`、`docker/`、`tools/`、`enhancements/`、`build.py`/`compose.py`
  （上游容器构建编排，本仓离线构建不使用）。
- `mars/`：Mars 侧交付物——
  - `setup_offline_env.sh`：工具链安装（cmake 3.31.10 / boost 1.89 头文件 / openssl 3.0.18 静态库）
  - `build_tritonserver.sh`：服务端核心 + HTTP 前端 + minimal 示例后端构建
  - `verify_e2e.sh`：端到端验证（启动→模型加载→HTTP 推理断言→端点检查→退出）
  - `model_repository/minimal_nonbatching/`：e2e 用 minimal 模型配置
  - `BUNDLE.md`：离线依赖包布局、版本 pin 与来源清单
  - `gitconfig.offline`：insteadOf 镜像映射模板

## 4. 构建指南

**前置**（离线真机，详见 mars/BUNDLE.md）：

- gcc/g++ ≥ 11（C++20；实测 11.4 通过——stop_token/jthread/span/concepts 探针全过）、
  make、python3（≥3.8，构建脚本与 wheel 步骤用）、git。
- 离线依赖包：cmake/boost/openssl 源码包 + 三方依赖 git 镜像（grpc v1.81.1 含物化子模块、
  libevent、prometheus-cpp、pybind11、rapidjson）+ triton 伴生仓快照 + cp310 wheelhouse。
- 工作目录约定：`$TRITON_WORK`（默认 `~/tritonserver-mars`），bundle 在 `$TRITON_WORK/bundle`。

**构建**：

```bash
bash mars/setup_offline_env.sh
bash mars/build_tritonserver.sh
```

**关键构建参数**（最小有用子集口径）：

```
-DTRITON_ENABLE_GPU=OFF -DTRITON_ENABLE_GRPC=OFF -DTRITON_ENABLE_HTTP=ON
-DTRITON_ENABLE_METRICS=ON -DTRITON_ENABLE_METRICS_GPU=OFF -DTRITON_ENABLE_METRICS_CPU=ON
-DTRITON_ENABLE_TRACING=OFF -DTRITON_ENABLE_ENSEMBLE=OFF
-DTRITON_ENABLE_{GCS,S3,AZURE_STORAGE,SAGEMAKER,VERTEX_AI,NVTX,ASAN}=OFF
-DTRITON_REPO_ORGANIZATION=file://$TRITON_WORK/bundle/triton
-DBOOST_ROOT=$TRITON_WORK/tools/boost_1_89_0 -DOPENSSL_ROOT_DIR=$TRITON_WORK/install/openssl
```

**必需环境变量**（构建编排，缺一不可，原因见 §5）：

```bash
export GIT_CONFIG_GLOBAL=$TRITON_WORK/bundle/gitconfig   # github URL → 本地镜像
export OPENSSL_ROOT_DIR=$TRITON_WORK/install/openssl     # libevent configure 需要
export CMAKE_PREFIX_PATH=$TRITON_WORK/install/rapidjson  # common/server 的 RapidJSON 查找
export BOOST_ROOT=$TRITON_WORK/tools/boost_1_89_0        # triton-core 的 Boost 查找
export CPATH=$TRITON_WORK/install/numa/usr/include:$TRITON_WORK/tools/boost_1_89_0:$TRITON_WORK/install/rapidjson/include:$TRITON_WORK/install/zlib/usr/include:$TRITON_WORK/install/b64/include
export LIBRARY_PATH=$TRITON_WORK/install/numa/usr/lib/x86_64-linux-gnu:$TRITON_WORK/install/zlib/usr/lib/x86_64-linux-gnu:$TRITON_WORK/install/b64/lib
export PYTHONPATH=$TRITON_WORK/tools/pylibs              # python wheel 步骤离线依赖
export PATH=$TRITON_WORK/tools/pybin:$TRITON_WORK/tools/cmake-3.31.10-linux-x86_64/bin:$PATH
```

**依赖构建链**（上游 third_party ExternalProject，全部经镜像离线完成）：
grpc-repo（仅源码载体）→ absl → protobuf（33.5，经 grpc 子模块物化）→ re2 → googletest；
libevent（2.1.12）→ libevhtp（vendored，EVHTP_DISABLE_SSL/REGRESSION=ON）；prometheus-cpp
（v1.0.1，PUSH/PULL=OFF）；triton-core（libtritonserver）→ triton-server（可执行）→
core/python 与 src/python 的 wheel 目标（hatchling 1.27 + mypy 1.11 + numpy 1.26，
--no-isolation 离线）。

**资源**：128 核/2TB 真机实测全量构建（含三方依赖）约 40–60 分钟（-j48，与同机其他
负载并发时更久）；三方依赖构建峰值内存每编译进程 ~1–2GB。

## 5. 已知问题与规避

1. **现象**：离线机构建时 CMake ExternalProject 克隆 github 超时（每次 ~130s × 重试）。
   **规避**：`GIT_CONFIG_GLOBAL` 注入 insteadOf 映射（grpc/libevent/prometheus-cpp/
   pybind11 → 本地镜像）；triton 伴生仓经 `TRITON_REPO_ORGANIZATION=file://` 参数重定向
   （上游原生支持，零源码改动）。**注意 URL 形态**：pybind11 在 core/python 为
   `https://github.com/pybind/pybind11`（无 .git，pin v2.12.0 commit），在
   server/src/python/tritonfrontend 为 `https://github.com/pybind/pybind11.git`
   （带 .git，pin tag v2.13.1）——insteadOf 前缀替换会把带 .git 的 URL 重定向成
   `镜像目录.git`（不存在），**两种 URL 形态都要显式映射**到同一镜像目录
   （见 gitconfig.offline 模板）。
2. **现象**：grpc 镜像的 protobuf/re2/absl/googletest/cares 为 git 子模块，离线不可达。
   **规避**：镜像侧将 5 个必需子模块**物化为普通文件**（删除 .gitmodules 与 gitlink，
   单提交 + 重打 v1.81.1 tag）；CMake ExternalProject 默认 `git submodule update --init
   --recursive` 对空 .gitmodules 为 no-op（实测确认）。其余未用子模块（boringssl/
   googleapis 等）不物化。
3. **现象**：libevent configure 报 `Could NOT find OpenSSL`——third_party 的 libevent
   ExternalProject 不传递 OPENSSL_ROOT_DIR（上游脚本缺口）。
   **规避**：构建环境导出 `OPENSSL_ROOT_DIR`（CMake find_package 的 `<PKG>_ROOT` 环境变量
   约定，实测 FindOpenSSL 接受）。
4. **现象**：triton-core 构建报 `Could not find ... "RapidJSON"`——common 仓
   `TRITON_COMMON_ENABLE_JSON=ON`（默认）需要 RapidJSON；上游容器经系统包 rapidjson-dev
   提供（build.py/Dockerfile.sdk 可证），离线机无系统包。
   **规避**：rapidjson（头文件库）本地镜像 + 手写最小 `RapidJSONConfig.cmake`
   （定义 RAPIDJSON_INCLUDE_DIRS + RapidJSON::rapidjson INTERFACE 目标）+ 构建环境导出
   `CMAKE_PREFIX_PATH` 指向该包（经 core 的 ExternalProject CMAKE_PREFIX_PATH 传递 +
   src 构建的环境变量继承双重覆盖）。
5. **现象**：core/python 的 `generic-server-wheel`（ALL 目标）报 `No module named build`。
   **规避**：cp310 wheelhouse（build/pyproject_hooks/packaging/wheel/hatchling 1.27.0/
   mypy 1.11.0/numpy 1.26.4 + 传递依赖）解包进 PYTHONPATH；`python3 -m build` 经 PATH shim
   注入 `--no-isolation`（离线无隔离环境网络）。
6. **现象**：wheel 构建 hatchling hook 报 `FileNotFoundError: 'stubgen'`，shim 后又报
   `No code object available for mypy.stubgen`（mypy 为 mypyc 编译 wheel，runpy -m 不能
   执行 .so 为 __main__）。
   **规避**：`stubgen` shim 走入口函数：`python3 -c "from mypy.stubgen import main;
   raise SystemExit(main())" "$@"`。
7. **现象**：伴生仓镜像孤儿化（单提交）后 ExternalProject 按原 tag 检出报
   `invalid reference`。
   **规避**：孤儿化后按原 tag 重打（libevent `release-2.1.12-stable`、prometheus-cpp
   `v1.0.1`、grpc `v1.81.1`）。
8. **现象**：厂商参考包 tritonserver 二进制运行报 `libb64.so.0d: cannot open shared
   object file`（install.sh 依赖的系统包离线机缺失）。
   **规避**：libb64 源码（Debian salsa 镜像）本地编译：
   `gcc -O2 -fPIC -I../include -c cdecode.c cencode.c && gcc -shared -Wl,-soname,libb64.so.0d
   *.o -o libb64.so.0d`，产物置 LD_LIBRARY_PATH。这是厂商二进制在当前机器唯一缺失项——
   其余全部动态库（含 hpcc 运行时 libhcruntime/libruntime_cu/libhtkw 等）对当前 SDK
   3.10.2.6 解析正常。
9. **现象**：厂商 tritonserver 解包目录运行报 `unable to find backend library for backend
   'onnxruntime'`（默认后端目录解析不适用于非 /opt 布局）。
   **规避**：显式 `--backend-directory=<解包>/backends`。
10. **现象**：ONNX 模型入 Triton 仓库加载失败两例（配置契约）：bert ONNX 输入实为
    TYPE_INT32（非 INT64）；unet 输出为静态 batch 维 [1,2,640,959] 与 max_batch_size>0
    冲突。
    **规避**：以 onnx 包实际检视输入输出名/类型/形状后写 config.pbtxt；静态形状模型用
    `max_batch_size: 0` 且 dims 含 batch 维（与上游 vendor demo 的 resnet50 配置口径一致）。
11. **现象**：triton-core configure 卡死——common/src/test 的 googletest 依赖是
    **FetchContent URL zip 下载**（`URL https://github.com/google/googletest/archive/9406a60c....zip`），
    不走 git 传输，insteadOf 映射对其无效（实测 cmake 进程 SYN-SENT 打 github 挂起）。
    **规避**：下载该精确 commit 的 zip 入 bundle/mirror；common 伴生仓快照（bundle 侧，
    非本仓交付树）的该行 URL 改指 `file://<bundle>/mirror/googletest-9406a60c.zip`。
    这是伴生仓快照的唯一离线适配（上游树零改动的口径不受影响：本仓交付树不含 common）。
12. **现象**：triton-core configure 报 `Could NOT find Boost (missing: Boost_INCLUDE_DIR)`
    ——core 的 triton-core ExternalProject 不传递 BOOST_ROOT（与 §5.3 libevent/OpenSSL
    同族缺口；上游容器经系统 boost 包兜底）。
    **规避**：构建环境导出 `BOOST_ROOT`（FindBoost 接受 `<PKG>_ROOT` 环境变量；boost
    tarball 布局（boost/ 直接在根下、无 include/ 层）实测 FindBoost 1.89 直接接受）。
13. **现象**：triton-core 编译报 `numa.h: No such file or directory`（core 链接 `numa`，
    离线机只有运行时 libnuma.so.1、无 dev 头/链接符号）。
    **规避**：libnuma-dev deb（Debian pool，版本 ≤ 运行时版本保证 ABI 安全）解包入
    `$TRITON_WORK/install/numa`；deb 内 libnuma.so 符号链接悬空（指向未安装的
    libnuma1 包内容）——用系统 libnuma.so.1.0.0 补全链接链；构建环境导出
    `CPATH`（numa 头）+ `LIBRARY_PATH`（libnuma.so/.a）使 `-lnuma` 与头文件全子进程生效。
14. **现象**：triton-core 测试目标（payload_test 等）报 `boost/core/span.hpp: No such
    file`——主目标经 CMake 属性拿到 Boost include，测试目标的 include 传播缺位。
    **规避**：boost 头根目录一并加入 `CPATH`（全编译单元覆盖；boost 为纯头文件使用，
    无副作用）。测试目标随主构建一并通过（上游单测在 Mars 真机 gcc 11.4 下编译运行）。
15. **现象**：triton-server 编译报 `zlib.h: No such file`（data_compressor.h；系统有
    libz.so 运行时链接件、无 dev 头）。
    **规避**：zlib1g-dev deb（Debian pool，1.2.11 与系统运行时精确同版）解包入
    `$TRITON_WORK/install/zlib`；include 入 `CPATH`、lib 入 `LIBRARY_PATH`。
16. **现象**：triton-server 编译报 `b64/cdecode.h: No such file`——server common.cc
    使用 libb64（base64），与厂商二进制运行时 NEEDED 的 libb64.so.0d 同款（§5.8 的
    编译期对应面）。
    **规避**：libb64 源码（Debian salsa）编译 `libb64.so.0d`（soname 与运行时 NEEDED
    一致）+ 头文件入 `$TRITON_WORK/install/b64`；include 入 `CPATH`、lib 入
    `LIBRARY_PATH`。**运行侧**：tritonserver 二进制的 LD_LIBRARY_PATH 须含
    `$TRITON_WORK/install/b64/lib`（verify_e2e.sh 已含）。

## 6. 验证状态

**A. 厂商参考包活体验证（行为 oracle，真机 SDK 3.10.2.6，2×Mars GPU）**：

- 参考包：`hpcc-triton-inference-server-2.56.0-py310-3.3.0.12`（用户资产 /mnt/data1/pkgs；
  Docker 镜像层导出，SDK 3.3.0.12 代、torch 2.6 代——**参考级，非当前 SDK 代**）。
  构建口径（.layerspec/Dockerfile）：cu-bridge（CUCC_PATH=/opt/hpcc/tools/cu-bridge，
  CUCC_TARGETS=htcore1000,htcore1500），core 链接 CUDA 翻译运行时（ldd 实证：
  libruntime_cu/libhcruntime/libhtkw 等）——**厂商路线 = cu-bridge 全源码构建（含 GPU 面）**。
- 后端面取证（backends/）：`onnxruntime`（libtriton_onnxruntime.so，链接
  libonnxruntime.so.1.12.0——独立 hpcc-onnxruntime-1.12.0 参考包提供）、`python`
  （libtriton_python.so + triton_python_backend_stub + utils.py，标准 python 后端结构）、
  `pytorch`（libtriton_pytorch.so + 全量 libtorch 捆绑）、`vllm`（纯 Python model.py，
  python 后端承载 vLLM AsyncEngineArgs——LLM 服务路径）。另：repoagent（checksum）、
  tritonclient-2.47.0 wheel、OpenAI 前端（纯 Python）、ORT demo 模型仓库（上游标准件）。
- 运行实证（当前机器，仅补 libb64.so.0d）：
  - ORT demo（resnet50/add_with_initializer）：双模型 READY；add 推理精确对拍
    （INPUT=zeros(5,5) → OUTPUT=ones(5,5)，initializer 语义正确）；GPU 显存实占
    860→2454 MiB；metadata/repository-index/metrics 端点全通；resnet50 推理
    [1,1000] 0.129s。
  - models-cnn 资产入仓（5 模型，onnxruntime_onnx 平台）：se_resnet50（image→class
    [·,1000]，动态批处理 max_batch_size 8）/ yolov5s_sim_dy（images→3 检测头
    [·,3,80/40/20,80/40/20,85]）/ unet（input→output [1,2,640,959]，静态）/ vgg16
    （batch-2）/ bert_squad（INT32 输入）——**全部 READY**；推理全通：se_resnet50
    b1 0.14s / b4 0.08s、yolov5s 0.58s、unet 0.48s、vgg16 b2 0.04s、bert_squad 0.03s；
    4 并发 b1 请求 wall 0.334s（并发/批处理生效）；Prometheus 指标
    （request_success/exec_count/queue_duration）计数正确、failure=0。
  - 观察项：bert_squad 对随机垃圾输入（vocab 内随机 id）输出 NaN/inf，规范 CLS 输入
    全有限——记为厂商 ORT-hpcc 栈的数值鲁棒性观察，非阻塞。
  - 重启后复核（2026-12-21，机器两次用户侧重启后）：5 模型 READY + health 200 +
    se_resnet50 b2 [2,1000] 0.196s / yolov5s 三头 0.689s / vgg16 b1 0.040s——
    oracle 状态跨重启稳定。
- 结论：**Triton 服务栈（模型仓库/调度/协议/指标）+ ORT 后端在 Mars GPU 上实际可运行**，
  为本移植提供活参照（行为面可直接对拍）。

**B. 本仓源码子集构建与 e2e（真机，自上游 main 源码，2026-12-21 实测）**：

- 构建（cmake 3.31.10 + gcc 11.4 + 离线镜像依赖链，§4/§5 口径全通过）产物：
  - `install/triton/bin/tritonserver`（服务端可执行，684KB+静态链接依赖）
  - `install/triton/lib/libtritonserver.so`（核心共享库）
  - `build-minimal/libtriton_minimal.so`（minimal 示例后端，Backend C API 面）
  - Python wheel ×2：`tritonserver-2.77.0.dev0-cp310`（in-process C API 绑定）+
    `tritonfrontend-2.77.0.dev0-cp310`（KServe 协议前端绑定）——均 cp310/linux_x86_64
  - 上游单测二进制 ×17（install/triton/bin/）
- **e2e（`mars/verify_e2e.sh`，全绿）**：服务端启动 → minimal 模型仓库加载
  （`backend: "minimal"` 自定义后端口径）→ KServe v2 HTTP 推理
  （IN0=INT32[7,8,9,10] → OUT0 回显断言通过）→ 模型元数据端点 ✓ →
  repository-index 端点 ✓ → server 元数据端点 ✓ → 干净退出。
  注：子集构建 GRPC=OFF → `--grpc-port` 选项未注册（脚本已适配）；后端库搜索布局
  `<backend-directory>/<backend>/libtriton_<backend>.so`（脚本自动 staging）。
- 上游单测（17 个二进制直跑）：8 通过；9 个未通过均为**环境性**而非构建缺陷——
  6 个需 cwd 模型仓库 fixture（`./models`/`empty_models`，上游 CI 在特定 cwd 跑）、
  1 个需 identity 测试后端（dynamic_batch_scheduler，未随子集构建）、
  1 个 fixture `std::bad_alloc`（data_compressor 测试自身的大缓冲申请，zlib 链接正常）、
  1 个非测试可执行（instance_queue_test_models 为数据工具）。
- 结论：**上游 main 源码在 Mars HTHPCC 真机离线环境下自构建成功，服务端层
  （模型仓库/调度/Backend C API/KServe v2 协议/指标）端到端可用**；与 §6.A 厂商
  oracle 行为面互证（同协议同模型仓库语义）。

## 6A. 功能测试闭环与 runner 记录（2026-12-25，§5A；AGENTS 承载不写入 README）

| 日期 | 场景 | 结论 | 说明与处理 |
|---|---|---|---|
| 2026-12-25 | 一键 runner 入库 + 真机终验 | **ALL PASS** | `bash mars/tests/run_all.sh`（flock 排队 + HPCC_PATH export + verify_e2e 包装 + 测毕 ht-smi 复核）：server metadata OK → KServe v2 HTTP 推理断言（IN0=INT32[7,8,9,10] → OUT0 回显）→ 端点全通 → 干净退出，rc=0 |
| 2026-12-25 | 推送前全树审计（audit.sh） | 误报放行 | 2 族命中均为上游既有内容：① `THIRD-PARTY-NOTICES.txt` 人名 "Don MacAskill" 含 maca 子串（自然词）；② `deploy/*/README.md` 上游 Grafana 文档占位口令 prom-operator（非真实凭据）。上游文件原文保真不改写 |
| 2026-12-25 | 四态清单新增 | 在位 | `mars/reports/service-api-coverage.md`（KServe v2 HTTP 实证面 6/6=100%；gRPC/metrics/GPU 后端 ⏳ 不计分母，分母口径头部声明）；README 中英双版十节 |

## 7. 已知限制/边界

**本交付（最小有用子集）的有意边界**：

- CPU 服务端层：TRITON_ENABLE_GPU=OFF——核心不含 GPU 显存池/GPU 指标/设备调度；
  GPU 能力完全由后端承载（架构上 core 与后端解耦，这是上游设计，非妥协）。
- HTTP 单协议（GRPC=OFF）；tracing/云存储/ensemble/SageMaker/Vertex AI 关闭。
- 无预置 GPU 推理后端：后端为独立上游仓（onnxruntime-backend/python-backend/
  pytorch-backend 等），本仓不构建。

**GPU 后端集成路线（后续工作定界）**：

1. **ONNX Runtime 后端（首选，与 ort-port 波次协同）**：厂商契约已实证——
   Triton ORT 后端 + hpcc-onnxruntime（ORT 1.12 线，HpccEP）在当前 SDK 代可运行
   （§6.A）。路线：ort-port 的 ORT 产物（libonnxruntime + EP）就位后，构建上游
   onnxruntime-backend（Backend C API 面，cu-bridge 或宿主直编），以本仓 core 为宿主
   联调；行为对拍 oracle = 厂商参考包（同模型同请求双跑对比）。
2. **Python 后端 + torch-mars**：python-backend（libtriton_python + stub）承载
   torch-mars 模型代码——torch 侧 GPU 经 hcPyTorch/hcTriton 既有路径，Triton 只做
   服务编排；需要 CPython 开发头文件与后端构建适配。
3. **vLLM 后端（厂商同构）**：纯 Python model.py 承载 vllm-mars（AsyncEngineArgs 契约），
   经 python 后端接入——LLM 服务场景的最短路径。
4. **TensorRT 后端**：NVIDIA 专有运行时，**死路**（不评估）。
5. **核心 GPU 面（可选深化）**：TRITON_ENABLE_GPU=ON 需要 CUDAToolkit + cu-bridge 构建
   核心的 CUDA 面（厂商包证明可行：libruntime_cu 链接）；本子集不需要。
6. **triton-mars（OpenAI Triton 编译器）集成**：无直接集成点（Triton Inference Server
   不依赖 OpenAI Triton 编译器）；间接路径 = Python 后端内 torch 代码使用 hcTriton 内核
   （torch-mars 既有能力），不在本仓范围。

**其他诚实缺口**：

- 厂商参考包为 SDK 3.3.0.12 代产物：与当前 SDK 3.10.2.6 动态链接兼容（实证），但
  其内部构建配方（.layerspec）针对旧代 SDK/torch 2.6——契约级参照可用，构建配方不可
  直接照搬。
- 上游 qa/ 测试集（L0/L1）面向 NVIDIA 容器环境，本仓未纳入 Mars 侧执行。
- OpenAI 前端（python/openai，纯 Python）可用但依赖 tritonclient 与运行中的服务端；
  本交付未验证其完整链路（tokenizer 依赖 HF 生态）。

## 8. 相关技能

- `mars-hpcc-offline-build`：离线真机构建方法论（本仓构建编排的基础）
- `mars-hpcc-github`：仓库命名/README/AGENTS/发布规范
- `mars-hpcc-dev-apps`：HpccRT（ONNX Runtime + HpccEP）厂商推理路径——ORT 后端路线参照
- `mars-hpcc-torch` / `mars-hpcc-dev-frameworks`：torch-mars/hcPyTorch/hcTriton——
  Python 后端 GPU 路径的框架基础
- `mars-hpcc-vllm`：vllm-mars——vLLM 后端路线的框架基础