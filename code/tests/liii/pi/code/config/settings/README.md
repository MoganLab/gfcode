# (liii pi code config settings) 模块函数索引

`(liii pi code config settings)` 提供全局 `settings.json` 与压缩设置的读写、以及 JSON 字典安全读取等工具过程。

使用时导入：

```scheme
(import (liii pi code config settings))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc json-dict-ref
```

## 函数分类索引

### JSON 与字典读取

- `json-dict-ref` - 从 JSON 字典对象中按符号或字符串键安全读取字段值
- `pi-read-json-file` - 安全读取并解析 JSON 文件

### 设置加载与保存

- `pi-load-settings` - 从 settings.json 文件加载全局设置
- `pi-save-default-thinking-level!` - 持久化默认思考等级到 settings.json
- `pi-save-default-model!` - 持久化默认模型到 settings.json
- `pi-save-hide-thinking-block!` - 持久化是否隐藏思考块到 settings.json
- `pi-load-compaction-settings` - 从 settings.json 加载会话压缩设置

### 压缩配置（`compaction` 节）

全局配置位于 `~/.gf/agent/settings.json` 的 `compaction` 字段：

- `enabled`：是否启用自动压缩，默认 `true`；命令行 `--no-auto-compact` 也会禁用。
- `reserveTokens`：可选整数。一旦显式设置，阈值固定为
  `contextWindow - reserveTokens`（严格超过时触发），优先于 50% 默认水位。
  未设置时，上下文窗口 ≥ `260 × 1024`（266,240）默认在 50% 水位触发，小于该值时在
  `contextWindow - 16384` 触发。
- `keepRecentTokens`：压缩时尽量保留的最近消息 token 数，默认 `20000`。

例如 `contextWindow` 为 `272000` 的自定义模型，在未设置 `reserveTokens` 时会在
`136000` tokens 触发自动压缩；若希望接近窗口上限再压缩，可显式设置
`"compaction": {"reserveTokens": 16384}`。

## 运行测试

```bash
bin/gf test tools/pi/tests/liii/pi/code/config/settings/
```

## 补充说明（源码注释迁移）

- JSON 对象（alist）取键值：键可为字符串或符号。空 JSON 对象在 `(liii json)` 中解析为 `(())`，故不能直接交给 `assoc`（要求每项都是 pair），这里自行遍历并跳过非 pair 项。
- `/model` Ctrl+S 持久化：只更新 `defaultProvider`/`defaultModel`，保留其他设置。Ctrl+T 切换思考块显隐后持久化：只更新 `hideThinkingBlock`，保留其他设置（对齐上游 `setHideThinkingBlock`；JSON 布尔值为符号 `true`/`false`）。
