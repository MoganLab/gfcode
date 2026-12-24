# (liii pi code core prompt-history) 模块函数索引

`(liii pi code core prompt-history)` 从会话 JSONL 文件中提取 user 提问，
供交互层在首次按 Arrow Up 时灌进编辑器历史。纯函数：不依赖 TUI、不写盘，
任何解析失败都降级为跳过。

使用时导入：

```scheme
(import (liii pi code core prompt-history))
```

## 查看函数文档

```bash
gf doc pi-session-file-prompts
gf doc pi-dir-prompt-history
```

## 函数分类索引

### 单文件读取
- `pi-session-file-prompts` - 读取单个会话文件里的 user 提问（按新到旧）

### 目录合并
- `pi-dir-prompt-history` - 合并会话目录下多个文件的 user 提问（按新到旧，够 limit 早停）


## 补充说明（源码注释迁移）

- 行级预筛：只有带 user 角色的行才值得解析，占绝大多数的 assistant / toolResult / 元数据行直接跳过（照 `%scan-all-messages-port`）。
- 条目转 user 提问文本：非 message 条目、非 user 角色、缺失内容与空文本一律返回 `#f`（content 字符串与块数组统一走 `pi-content->text`）。单行转提问文本，解析与投影的异常一律降级为跳过。
- 第一阶段：流式预筛候选行，按文件内出现位置逆序累积（尾部最新）。只做子串判定，不解析 JSON，也不逐行 catch。
- 第二阶段：按新到旧解析候选行，够 limit 即停（更旧的行不再解析）；limit 为 `#f` 时不设上限。返回顺序与候选行一致（新到旧）。
- 单个会话文件里的 user 提问按新到旧返回（最多 limit 条）。正整数 limit 归一化：缺省或非正整数视为不设上限（`#f`）。
- 目录下的会话文件列表按文件名降序（ISO 时间前缀，字典序即时间序，与 `find-latest-session-file` 同口径）；目录不存在或不可读返回空列表。目录里多个会话文件的 user 提问按新到旧合并，累积够 limit 即早停不再读取更旧的会话文件。
