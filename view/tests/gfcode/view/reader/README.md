# (gfcode view reader)

`gf view` 与交互式 `/view` 共用的参数校验、内容加载与阅读器构造逻辑。两个入口采用完全相同的参数规则（`-h`/`--help`、`--ref <ref>` 或单个文件），不依赖 Pi 应用状态。

- `parse-view-args` 将参数列表解析为统一向量 `#(help? ref file error)`。
- `view-content` 根据解析结果加载文件或 Git 差异，返回内容向量 `#(status title make-preview text extra-args)`，`status` 为 `'help`、`'error`、`'no-diff` 或 `'ok`。
- `make-view-reader` 用 `'ok` 内容构造只读阅读器组件，供交互模式挂到 `active-selector`。
- `view-plain-text` 用于 CLI 非交互模式，输出清理终端控制序列后的原文。

```bash
gf test tests/gfcode/view/reader/
```
