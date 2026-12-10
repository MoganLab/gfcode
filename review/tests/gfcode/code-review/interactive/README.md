# (gfcode code-review interactive) 模块函数分类索引

`(gfcode code-review interactive)` 提供交互式 `/review` 命令的参数转换与 worker 会话请求构造。

使用时导入：

```scheme
(import (gfcode code-review interactive))
```

## 查看函数文档

```bash
gf doc pi-code-review-command
```

## 函数分类索引

### 交互命令

- `pi-code-review-command` - 将 `/review` 参数转换为通用 worker 可执行的审查请求；
  结构化审查失败时经 ctx 的 `fallback-runner` 请求一次降级重试

会话在请求携带的 `run-isolated` 窗口内执行：窗口同时抑制自动注入并开启 guard 只读叠加层（见 [policy/README.md](../policy/README.md)），主会话与降级重试都受同一约束。
