# (gfcode code-review prompt) 模块单元测试

测试 `review/gfcode/code-review/prompt.scm` 的审查提示词构建逻辑，覆盖 Diff Review 与 File Review 两种模式及其降级提示词。

- `pi-build-review-prompt` 根据传入的 records 形态分发：含 `status` 字段时构建 Diff Review 提示词，否则构建 File Review 提示词。
- Diff Review 提示词要求只审查本次变更引入的问题，小 diff 内嵌完整补丁，大 diff 改为内嵌变更文件清单与准确的比较范围并要求模型通过 Bash 分段读取剩余 diff。
- `pi-build-fallback-prompt` 同样按模式分发，Diff Review 降级提示词保留相同的 diff 范围约束。

运行命令：

```bash
gf test review/tests/gfcode/code-review/prompt/
```
