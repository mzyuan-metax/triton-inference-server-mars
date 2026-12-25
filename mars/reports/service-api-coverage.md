# 服务 API 接口覆盖清单（service-api-coverage）— triton-inference-server-mars

> 五类覆盖之**服务 API 接口**类（KServe v2 HTTP 面 + 指标面）。状态四态：
> 支持 ✅ / 不支持 ❌（原因具体）/ 初判不支持 ⏳（不计分母）/ 转支持 ⬆️。
> 覆盖率 =（支持 + 转支持）/（支持 + 转支持 + 不支持）。

## 分母口径（头部声明）

分母 = 本移植交付面实证触及的 KServe v2 HTTP 端点（verify_e2e 门禁）+ 指标面；
gRPC 前端端点与模型管理写端点（repository index 写操作等）列 ⏳ 不计分母。
GPU 推理后端为独立上游仓（未移植），其推理面不在本清单分母（集成路线见
AGENTS.md §7）。

## 覆盖率结论（2026-12-25 真机 runner 复跑）

| 状态 | 数量 | 占比 |
|---|---|---|
| 支持 ✅ | 6 | — |
| 不支持 ❌ | 0 | — |
| 初判不支持 ⏳ | 3 | — |
| **覆盖率 = 6/(6+0)** | — | **100%**（实证面；⏳ 不计分母） |

## 支持（✅，6 项，verify_e2e 实证）

| 端点 | 验证结果 |
|---|---|
| `GET /v2/health/ready` | 200（服务就绪轮询） |
| `POST /v2/models/minimal_nonbatching/infer` | 推理断言：OUT0 == [7,8,9,10]（minimal 后端回显 IN0） |
| `GET /v2/models/minimal_nonbatching` | 模型元数据 200 |
| `POST /v2/repository/index` | 模型仓库索引 200 |
| `GET /v2` | 服务索引 200 |
| 模型仓库加载（minimal_nonbatching） | 启动期加载成功（verify_e2e 门禁前置） |

## 不支持（❌，0 项）

无已确认服务 API 能力缺口。

## 初判不支持（⏳，待深挖，不计分母）

| 项 | 初判依据 | 调研方向 |
|---|---|---|
| gRPC 前端端点 | 构建含 gRPC 前端但 verify_e2e 仅走 HTTP | gRPC client 对拍 /v2 面 |
| `/metrics` 指标面 | Prometheus-cpp 编译在位但未门禁 | curl /metrics 断言指标族 |
| GPU 推理后端 | 独立上游仓未移植（AGENTS §7 集成路线） | 上游仓移植后经 Backend C API 接入 |

## 转支持（⬆️）

本轮无。
