# PERF — triton-inference-server-mars 性能台账（2026-12-25 优化轮 #5）

> 方法：服务层时延/并发探针（KServe v2 HTTP，minimal 示例后端，CPU 服务层——
> 本子集 GPU 面由后端承载，core 不含 GPU 调度，时延口径即服务编排开销）。
> 真机：tritonserver 自上游 main 源码构建产物（install/triton + verify-backends
> staging 口径，同 verify_e2e.sh）。

## 服务层基线（2026-12-25 实测）

| 项 | 结果 |
|---|---|
| 顺序请求 n=50（INT32[4] infer 回显） | median **0.169 ms** / p95 **0.287 ms** |
| 并发 C=4，n=40 | wall 0.016 s = **2437.6 rps** |

## 解读与优化结论

1. **服务编排开销亚毫秒级**：KServe v2 HTTP + 模型仓库路由 + minimal 后端回显
   全链路 median 0.169 ms——服务层非瓶颈；推理时延由后端（ORT 等）决定。
2. **并发扩展性**：C=4 下 2437 rps（单请求串行 ~5900 rps 量级上限的编排无关部分），
   请求级并发由 core 调度器承载（minimal 后端单实例，未触发队列放大）。
3. 与厂商 oracle（§6.A 实证：se_resnet50 b4 0.08s、4 并发 wall 0.334s 含 GPU 推理）
   口径差异说明：本基线为 CPU 服务层 + 回显后端，不含 GPU 推理时延。
4. 后续波次（后端集成后）：ORT 后端推理时延/动态批处理收益基线（max_batch_size 扫描）。

## 复现命令

```bash
# 服务拉起口径同 mars/verify_e2e.sh（install/triton/lib + vendor-libs +
# verify-backends/minimal staging + --allow-http=true）；探针 = 50 顺序 + 40 并发
# (C=4) KServe v2 infer 计时（见本仓性能探针脚本口径）
```
