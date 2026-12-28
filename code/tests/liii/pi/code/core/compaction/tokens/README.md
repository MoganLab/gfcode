# (liii pi code core compaction tokens) 模块函数分类索引

`(liii pi code core compaction tokens)` 提供上下文 token 估算、压缩阈值判定与压缩配置能力。

使用时导入：

```scheme
(import (liii pi code core compaction tokens))
```

## 查看函数文档

```bash
gf doc pi-estimate-content-chars
gf doc pi-should-compact?
gf doc make-pi-compaction-settings
```

## 函数分类索引

### Token 估算

- `pi-estimate-content-chars` - 估算消息内容的字符数
- `pi-estimate-message-tokens` - 估算单条消息占用的 token 数
- `pi-context-token-estimate` - 汇总上下文 token 估算信息
- `pi-context-token-estimate?` - 判断对象是否为上下文 token 估算记录
- `pi-context-token-estimate-tokens` - 读取上下文 token 估算记录的总 token 数
- `pi-context-token-estimate-usage-tokens` - 读取上下文 token 估算记录的使用 token 数
- `pi-context-token-estimate-trailing-tokens` - 读取上下文 token 估算记录的尾部 token 数
- `make-pi-context-token-estimate` - 创建上下文 token 估算记录

### 压缩配置

- `pi-should-compact?` - 判断当前上下文 token 数是否达到压缩阈值

### 阈值与配置优先级

1. `enabled=false` 或 `contextWindow <= 0` 时不触发自动压缩。
2. 显式配置了合法的整数 `reserveTokens` 时，始终以配置为准：
   `contextTokens > contextWindow - reserveTokens`（严格大于）。通过
   `make-pi-compaction-settings` 创建的 settings 也视为显式配置。
3. 未显式配置 `reserveTokens`（包括 `settings.json` 缺省该字段、仅配置 `enabled` 或
   `keepRecentTokens`、字段值非法回退默认）：
   - `contextWindow >= 260 × 1024`（266,240）时，按 50% 水位判定：
     `contextTokens * 2 >= contextWindow`（达到一半即触发）；
   - `contextWindow < 260 × 1024` 时，沿用默认 `reserveTokens=16384`：
     `contextTokens > contextWindow - 16384`。

| contextWindow         | 未显式配置时的触发点 | 比例  |
| --------------------: | -------------------: | ----: |
| 256,000               | 239,617              | 93.6% |
| 262,144（256 × 1024） | 245,761              | 93.8% |
| 266,240（260 × 1024） | 133,120              | 50%   |
| 272,000               | 136,000              | 50%   |
| 1,000,000             | 500,000              | 50%   |

`pi-compaction-default-settings` 返回的 `reserveTokens` 访问值仍为 `16384`（小窗口默认值），
但不视为显式配置。`pi-compaction-settings->json` 只序列化显式设置的 `reserveTokens`，
因此未显式设置时 JSON 往返后仍保留动态默认水位语义。

- `pi-compaction-default-settings` - 获取默认的压缩配置
- `make-pi-compaction-settings` - 创建压缩配置记录
- `pi-compaction-settings?` - 判断对象是否为压缩配置记录
- `pi-compaction-settings-enabled` - 读取压缩配置中的启用状态
- `pi-compaction-settings-reserve-tokens` - 读取压缩配置中的预留 token 数
- `pi-compaction-settings-keep-recent-tokens` - 读取压缩配置中的保留 token 数

## 补充说明（源码注释迁移）

- 图片无法按文本字数换算，按每张约 1024 tokens 预留。
