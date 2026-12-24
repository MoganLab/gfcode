# (gfcode code-review model) 模块函数分类索引

`(gfcode code-review model)` 提供交互式 `/review` 的默认模型选择与生命周期恢复逻辑。

## 函数分类索引

- `review-default-chain` - 本地 `all-in-one.json` 中 `best` 链存在且含节点时返回 `"best"`，否则返回 `#f`
- `make-review-model-hooks` - 构造一次 Review 命令的模型 hooks（返回含 `prepare`、`isolate`、`restore`、`sink` 的 alist）：
  - `original` 优先取 ctx 的 `entry-model`（前台提交 `/review` 时的界面模型），缺省取 `base-cfg` 的 `provider`/`model-id`；不调用 `get-request-model`，避免提前消费选择通道。
  - `prepare` 先调用 base cfg 的 `prepare-request`；`manual?` 为假且配置了 `best` 链时覆盖为 `all-in-one/best`，否则原样返回。
  - `sink` 由 worker 在消费带 `model_select` 标记的快照时调用，把 `manual?` 粘性置为真（显式选回原模型同样生效），后续 `/thinking` 快照不会误触发；同时立即清除页脚覆盖。
  - `isolate` 只包裹单次隔离执行：进入时若未手动选模则显示 `best` 页脚覆盖，退出时仅清除该临时页脚覆盖，**不恢复模型**。
  - `restore` 幂等，整条命令结束时调用一次：清除临时页脚覆盖并通过 `model-restorer` 恢复 `original`（无 `model-restorer` 时仅清页脚覆盖）。
