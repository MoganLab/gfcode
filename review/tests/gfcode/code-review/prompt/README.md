# (gfcode code-review prompt) 模块单元测试

测试 `review/gfcode/code-review/prompt.scm` 的审查提示词构建逻辑，覆盖 Diff Review 与 File Review 两种模式及其降级提示词。

- `pi-build-review-prompt` 根据传入的 records 形态分发：含 `status` 字段时构建 Diff Review 提示词，否则构建 File Review 提示词。
- Diff Review 提示词要求只审查本次变更引入的问题，小 diff 内嵌完整补丁，大 diff 改为内嵌变更文件清单与准确的比较范围并要求模型通过 Bash 分段读取剩余 diff。
- `pi-build-fallback-prompt` 同样按模式分发，Diff Review 降级提示词保留相同的 diff 范围约束。

运行命令：

```bash
gf test review/tests/gfcode/code-review/prompt/
```


## 补充说明（源码注释迁移）

- File Review 审查完整文件内容。Diff Review 仅审查本次变更引入的问题。大 diff 不内嵌完整补丁改为给出变更文件清单与准确的比较范围，要求模型通过 Bash 分文件、分段读取剩余 diff。
- 统一入口根据 records 形态分发到 Diff Review 或 File Review。Diff Review 降级提示词保留相同的 diff 范围约束。File Review 降级提示词审查完整文件。
