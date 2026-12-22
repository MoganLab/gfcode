# (gfcode code-review model) 模块函数分类索引

`(gfcode code-review model)` 提供交互式 `/review` 的默认模型选择与生命周期恢复逻辑。

## 函数分类索引

- `review-default-chain` - 本地 `all-in-one.json` 中 `best` 链存在且含节点时返回 `"best"`，否则返回 `#f`
- `make-review-model-hooks` - 构造单次 review（含 fallback）的模型 prepare 与隔离窗口过程：默认临时使用 `all-in-one/best`，检测到手动切换后采用用户选择，退出时通过 `model-restorer` 恢复原模型
