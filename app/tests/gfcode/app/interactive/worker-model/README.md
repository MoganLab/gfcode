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
