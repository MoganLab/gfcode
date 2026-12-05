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
