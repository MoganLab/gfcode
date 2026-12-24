# (liii pi agent tools-compat) 模块函数索引

`(liii pi agent tools-compat)` 提供 agent 工具层对 JSON 与 legacy alist 块/消息的兼容转换辅助。

使用时导入：

```scheme
(import (liii pi agent tools-compat))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc %to-block-list
```

## 函数分类索引

- `%alist?` - 判断对象是否为元素全为 pair 的真列表
  - s7 的 `assoc` 要求对象是「元素全为 pair 的真列表」：`(1 2)`、`("a" "b")`、
    点对等形状会抛 `type-error`。供调用方在 `assoc` 前做形状校验。
- `%maybe-json-block` - 将 JSON dict / legacy alist 形状的块归一化为 pi 块
  - 非 alist 的 pair（`(1 2)`、`("a" "b")`、点对）不能交给 `assoc`，直接原样返回。
- `%maybe-json-msg` - 将 JSON dict 形状的消息归一化为 pi 消息
- `%content-item->block` - 把单个 content 元素归一化为块
  - 逐元素归一化：块原样保留，字符串转文本块，其余尝试 JSON/alist 转块，
    保证产出全是块对象而非裸字符串。
- `%to-block-list` - 将 content（vector/list/字符串）转为块列表
