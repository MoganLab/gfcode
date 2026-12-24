# (liii pi code core tools read) 模块函数分类索引

read 工具：读取文件内容。

## 查看函数文档

使用以下命令查看函数文档和测试用例：
```bash
bin/gf doc "函数名"
```

## 函数分类索引

### 导出函数

- `pi-read-schema`
- `pi-execute-read`
- `pi-arg-ref`
- `pi-resolve-path`
- `pi-abs-path`
- `pi-keyword-value`
- `pi-get-agent-dir`
- `pi-int-arg`


## 补充说明（源码注释迁移）

- JSON 空对象表示为 `(())`，不是 assoc 可遍历的键值列表。
- 工具参数中的整数规范化：模型偶尔用 `1.0`/`90.0` 这类浮点形式表示行号（JSON 解析后是 double），数值上确实是整数的按整数处理；`1.5` 这类无法安全转换的给出清晰的参数错误，避免把 `list-drop`/`list-take` 的内部类型错误泄露给调用方。超出 double 可精确表示的范围无法安全转换为整数；要求数值上恰好是整数。
- 绝对化路径（`~` 展开 + 相对路径按 cwd 解析），返回 path 对象。扩展和会话都支持显式 agent 目录，仅无覆盖时的默认目录不同。
- JSON 配置文件目录：`settings.json` / `auth.json` / `models/providers.json` / `models/`（provider 与模型配置）/ `models-store.json` / `web-search.json` 等所在目录。优先级：显式目录参数 > `GF_CONFIG_DIR` > `PI_CODING_AGENT_DIR` > `~/.gf/agent`。返回绝对路径（path 对象），与会话目录的解析无关。下沉至此模块以避免 `(liii pi code config)` 与 `(liii pi code cli args)` 之间的循环导入（discovery 经由 config 间接依赖 args，args 又依赖 discovery）。
- model 判断：model-meta 统一为 record 后，视觉能力查询改从 models-store 目录行（alist，含 `"input"` 字段）进行；record 无法查询时保守地返回 `#t`（旧 alist 形态保留兼容）。从 cfg 的 models-store 目录查当前模型原始条目（含 `"input"` 字段），未命中返回 `#f`。优先级：显式 `:model` > cfg 的 models-store 目录行 > cfg 的 model-meta；目录行是唯一携带 `"input"` 视觉能力信息的形态。模型偶尔用 `1.0`/`90.0` 这类浮点形式表示行号，统一规范化为整数。对齐 pi 的 `fsAccess(R_OK)`：不可读时早失败给出清晰错误。
