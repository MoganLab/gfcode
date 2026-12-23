# (gfcode code-review diff) 单元测试

测试 `review/gfcode/code-review/diff.scm` 的 Diff Review 变更收集逻辑：

- `PI_REVIEW_DIFF_MAX_CHARS` - 内嵌提示词的内容预算常量
- `pi-collect-review-diff` - 按比较范围获取 unified diff 与变更文件清单

Git 命令通过注入 `runner` 测试接缝模拟，真实仓库行为用 `with-temp-dir` 构造临时 Git 仓库验证。运行命令：

```bash
gf test review/tests/gfcode/code-review/diff/
```
