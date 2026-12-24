# (liii pi ai models list) 模块函数分类索引

`(liii pi ai models list)` 提供了 Pi Coding Agent 的模型列表查询、表格排版与搜索过滤功能。

## 查看函数文档

使用以下命令查看函数文档和测试用例：
```bash
gf doc "函数名"
```
或者指定库名：
```bash
gf doc liii/pi/ai/models/list "函数名"
```

## 函数分类索引

### 一、模型查询与过滤
- `pi-list-models` - 查询并排序全部或指定 provider 的可用及未激活模型行列表
- `pi-usable-models` - 已激活模型列表（与 config TUI、--list-models 的 ● 判定一致，供 /model 选择器）
- `pi-split-search-tokens` - 将搜索关键词字符串按空格拆分为 token 列表
- `pi-fuzzy-match-model?` - 判断搜索词是否与模型名称或 provider 进行子序列模糊匹配

### 二、终端表格格式化
- `pi-format-models-table` - 将模型行列表排版为对齐的终端文本表格，支持状态符号与高亮/暗显色彩渲染
- `pi-format-token-count` - 将 token 数值格式化为人类可读格式（如 128K、1.0M）

## 字段与激活语义说明

- 模型行 alist 的关键字段：
  - `reasoning`：JSON 中的布尔值在内部可能为符号 `'true`/`'false`，必须经 `pi-model-supports-reasoning?` 归一化为 `#t`/`#f`，否则 `'false` 会被当作真值。
  - `contextWindow`：上下文窗口 token 数，供 `/model` 切换后同步页脚左下角上下文占比的容量分母；目录缺失时为 `#f`，由上游内置目录补齐或沿用页脚最近一次已知容量。
  - `thinking-levels`：模型可用思考级别（`pi-model-thinking-levels`，对齐上游 `getSupportedThinkingLevels`），`/model` 切换后按新模型的可用级别收敛当前思考等级。
- `pi-usable-models` 的「已激活」定义：与 `gf pi config`、`--list-models` 的 `●` 判定一致（即白名单激活）。provider 集合直接取 user catalog（模型目录）中的全部 provider，不再叠加凭证过滤；缺凭证报错留在请求期（config.scm 的 api-key 解析阶段）。这与上游 pi `getAvailableSnapshot` 的凭证过滤语义是有意的分歧。返回条目为 `(provider id name reasoning thinking-levels contextWindow ...)` alist 列表，按 `provider`/`id` 排序供 TUI `/model` 选择器使用。
