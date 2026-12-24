# (gfcode app interactive worker-model) 模块函数索引

`(gfcode app interactive worker-model)` 提供模型选择与请求前刷新逻辑：独立于 jobs-chan 的“最新请求选择”通道，在每次新 Provider 请求前解析最新选择并派生完整 effective-cfg。

使用时导入：

```scheme
(import (gfcode app interactive worker-model))
```

## 函数分类索引

- `pi-worker-make-prepare-request` - 构造 prepare-request 过程（排空通道、latest-wins、派生并保存 effective-cfg）；当最新快照带 `model_select` 标记时，除派发扩展事件外还会调用 cfg 中可选的 `model-select-sink` 过程
- `pi-worker-apply-selection` - 把一条选择快照应用到 base-cfg，派生完整配置（跨 provider 执行 augment）
- `pi-worker-merge-model` - 使用与扩展临时覆盖共用的 `pi-derive-request-model`，覆盖模型相关项并按新 provider 重同步 OAuth 刷新钩子（含同 provider 切模）
- `pi-make-effective-cfg-box` / `pi-effective-cfg-ref` / `pi-effective-cfg-set!` - runtime/effective-cfg 容器

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- worker 线程重新求值调用链上的助手须导出
- runtime/effective-cfg 容器：贯穿同一 Worker 的多个 job，
- 每次请求前由 prepare-request 更新，避免回到 run 启动时的旧配置。
- 用 vector(1) 表示可变 box，兼容线程间共享语义。
- 把一条选择快照 (provider model-id thinking-level thinking-level-explicit?)
- 应用到 base-cfg，派生完整配置。跨 provider 时执行 augment-pi-config，
- 确保 provider-api、认证、请求头、代理及上下文窗口同步更新。
- 先应用 thinking（同 provider 内切换不触发 augment）
- 排空 request-selection-chan，返回最后一项选择快照；通道为空返回 #f。
- 构造 prepare-request 过程，安装到 cfg 供 Agent 层在每次新请求前调用。
- 行为：
- 1. 排空 request-selection-chan（latest-wins），取最后一项选择。
- 2. 有新选择时派生完整 effective-cfg 并保存到 box；无则沿用 box 中的当前值。
- 3. 返回本次有效的 cfg。
- 不回退到 run 启动时的旧配置；派生或认证失败由调用方异常路径处理。
