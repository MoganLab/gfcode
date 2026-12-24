# (gfcode code-review diff) 单元测试

测试 `review/gfcode/code-review/diff.scm` 的 Diff Review 变更收集逻辑：

- `PI_REVIEW_DIFF_MAX_CHARS` - 内嵌提示词的内容预算常量
- `pi-collect-review-diff` - 按比较范围获取 unified diff 与变更文件清单

Git 命令通过注入 `runner` 测试接缝模拟，真实仓库行为用 `with-temp-dir` 构造临时 Git 仓库验证。运行命令：

```bash
gf test review/tests/gfcode/code-review/diff/
```


## 补充说明（源码注释迁移）

- Diff Review 内嵌提示词的内容预算（字符数）：不超过预算时把完整 unified diff 直接放进提示词；超过预算时改为只内嵌变更文件清单与准确的比较范围，要求模型通过 Bash 分文件、分段读取剩余 diff。
