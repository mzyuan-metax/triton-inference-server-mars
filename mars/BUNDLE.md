# BUNDLE.md — 离线依赖包布局与来源

本仓构建在离线 Mars HTHPCC 真机上进行（无外网、无 docker、无系统 C++ 开发包）。
所有外部依赖经「离线依赖包」预置。包**不入 git**（体积与许可），按本清单在构建机
`$TRITON_WORK/bundle/`（默认 `~/tritonserver-mars/bundle/`）布置。

## 布局

```
bundle/
├── sources/                        # 系统级源码包
│   ├── cmake-3.31.10-linux-x86_64.tar.gz     # Kitware 官方二进制包（>=3.31.8 为上游硬要求）
│   ├── boost_1_89_0.tar.gz                   # 仅取 boost/ 头文件（boost::core/span、
│   │                                         #   boost/interprocess、boost/algorithm——均头文件库）
│   └── openssl-3.0.18.tar.gz                 # 源码包，no-shared 静态构建（core 链接 Crypto/SHA-256）
├── mirror/                         # git 镜像（孤儿单提交仓库，tag 按上游 pin 重打）
│   ├── grpc/                       # v1.81.1——protobuf/re2/abseil-cpp/cares/googletest
│   │                               #   5 个必需子模块已物化为普通文件（.gitmodules 移除）
│   ├── libevent/                   # release-2.1.12-stable
│   ├── prometheus-cpp/             # v1.0.1
│   ├── pybind11/                   # 含 v2.12.0 pin commit 3e9dfa28（core/python 与
│   │                               #   tritonfrontend 的 FetchContent pin）
│   ├── rapidjson/                  # master 297637bc（头文件库；另提供手写最小
│   │                               #   RapidJSONConfig.cmake——见 AGENTS.md §5.4）
│   └── googletest-9406a60c.zip     # common/src/test 的 FetchContent URL pin
│                                   #   （URL zip 不走 git insteadOf——common 快照
│                                   #   的 URL 已改指本地 file://，见 AGENTS.md §5.11）
├── triton/                         # triton 伴生仓快照（孤儿单提交，branch main）
│   ├── core.git/  common.git/  third_party.git/  backend.git/
│   │                               # common 快照含 1 处离线适配：googletest FetchContent
│   │                               #   URL → 本地 file:// zip（唯一快照级改动，见 AGENTS.md §5.11）
│   └── （server 仓 = 本仓自身，无需镜像）
├── debs/                           # 系统 dev 包（dpkg-deb -x 解包，不安装）
│   └── libnuma-dev_2.0.12-1+b1_amd64.deb   # core 链接 -lnuma；版本 ≤ 运行时
│                                           # libnuma.so.1 保证 ABI 安全（AGENTS §5.13）
├── wheelhouse/                     # cp310 wheel（python wheel 目标离线构建）
│   ├── build / pyproject_hooks / packaging / wheel
│   ├── hatchling==1.27.0 / mypy==1.11.0 / numpy==1.26.4（<2）
│   ├── mypy_extensions / typing_extensions / tomli / platformdirs / pathspec /
│   │   pluggy / trove_classifiers
│   └── onnx==1.16.1 / protobuf（模型检视工具，可选）
├── gitconfig                       # insteadOf 镜像映射（构建时经 GIT_CONFIG_GLOBAL 注入）
└── manifest.txt                    # 版本 pin 与上游 SHA 清单
```

## 上游 pin（bundle 构建时刻，2026-12-20/21）

| 组件 | pin | 说明 |
|---|---|---|
| server（本仓基线） | main `ae3f188d`（TRITON_VERSION 2.77.0dev） | 上游 main 快照 |
| core | main `a4cbd737` | 伴生仓无 release tag |
| common | main `53b818bb` | 同上 |
| third_party | main `e8648293` | 同上 |
| backend | main `c92e0b51` | 同上 |
| grpc | v1.81.1 | third_party CMakeLists pin |
| libevent | release-2.1.12-stable | 同上 |
| prometheus-cpp | v1.0.1 | 同上 |
| pybind11 | 3e9dfa28（v2.12.0） | core/python + tritonfrontend pin |
| rapidjson | 297637bc（master） | 替代上游容器系统包 rapidjson-dev |
| cmake / boost / openssl | 3.31.10 / 1.89.0 / 3.0.18 | 系统级依赖 |

## 镜像重定向机制（零源码改动）

1. **triton 伴生仓**：上游 CMake 原生参数 `TRITON_REPO_ORGANIZATION` 指向
   `file://$TRITON_WORK/bundle/triton`（FetchContent 从本地镜像拉取）。
2. **三方硬编码 URL**（third_party CMakeLists 内 grpc/libevent/prometheus-cpp/pybind11）：
   `git config url."<local-mirror>".insteadOf "<github-url>"` 经 `GIT_CONFIG_GLOBAL`
   注入构建环境（git ≥ 2.32；子模块 URL 同样被重写）。模板见 `gitconfig.offline`。

## 布置步骤（构建机）

```bash
# 1) 创建目录并放入 sources/mirror/triton/wheelhouse（内容见上；从有网机器预收集）
# 2) gitconfig 路径按实际工作目录修正（file:/// 绝对路径）
# 3) 安装工具链 + 构建
bash mars/setup_offline_env.sh
bash mars/build_tritonserver.sh
```

工具链安装细节（pylibs 解包、python3/stubgen shim、rapidjson 配置包）由
`setup_offline_env.sh` 与本仓构建脚本承载；机制说明见 AGENTS.md §4/§5。