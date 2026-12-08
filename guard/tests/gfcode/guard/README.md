# (gfcode guard) 模块函数分类索引

`(gfcode guard)` 是 Guard 插件的单文件入口，通过现有扩展发现与加载机制注册 `tool_call` 监听器。

当前仅提供最小插件闭环：精确拦截 bash 命令 `echo "Hello World"`，其他工具调用继续执行。不包含 AST 分析、JSON 配置或路径策略。

使用时由扩展加载器调用：

```scheme
(import (gfcode guard))
```

## 扩展入口

- `extension` - 注册 Guard 的 `tool_call` 监听器，返回 `"guard-loaded"`。
