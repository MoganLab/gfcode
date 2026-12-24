# (liii pi ai api anthropic-messages cache) 模块函数索引

`(liii pi ai api anthropic-messages cache)` 提供 Anthropic prompt caching 断点构造：在 system 块、最后一个工具声明、最后一条 user 消息的末尾 content 块三处挂 `cache_control: {"type": "ephemeral"}` 断点，断点前的稳定前缀可被供应商复用，提升缓存命中率。

使用时导入：

```scheme
(import (liii pi ai api anthropic-messages cache))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc anthropic-system-blocks
```

## 函数分类索引

### 缓存断点

- `anthropic-system-blocks` - system 提示词转为挂断点的 content block 数组
- `anthropic-tool-decls-add-cache-control` - 最后一个工具声明挂 cache\_control 断点
- `anthropic-messages-add-cache-control` - 最后一条 user 消息末尾 content 块挂断点

## 补充说明

- 与上游 pi 对齐，断点之前的内容（tools + system + 历史 messages）跨轮字节级一致时，供应商可直接复用缓存前缀。
- `anthropic-tool-decls-add-cache-control` 若目标最后一个工具声明已带 `cache_control` 则保持原样不重复追加；`anthropic-messages-add-cache-control` 对非 vector 或空 vector 消息原样返回，非 user 角色的最后一条消息不挂断点，content 为 vector 时只处理其最后一个块。
