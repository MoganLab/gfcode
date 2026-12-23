# (gfcode code-review request) 模块单元测试

测试 `review/gfcode/code-review/request.scm` 的审查请求准备逻辑。

`pi-prepare-code-review` 按是否显式指定文件区分两种审查模式：

- **Diff Review**（默认）：未显式指定文件时，按比较范围收集 `git diff`，只审查本次变更引入的问题。diff 为空时返回 `review-no-files`，git 失败返回 `review-error`，有变更返回 `review-session-request`，其 `records` 携带 diff 收集结果。
- **File Review**：显式指定文件路径时，读取这些文件的内容并审查文件本身，沿用 `pi-collect-changed-files` 与 `pi-review-file-records`。

运行命令：

```bash
gf test review/tests/gfcode/code-review/request/
```
