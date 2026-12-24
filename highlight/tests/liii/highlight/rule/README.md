# (liii highlight rule) 模块函数分类索引

`(liii highlight rule)` 提供了 Kate 兼容的语法高亮规则模型与匹配执行引擎。

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc liii/highlight/rule "函数名"
```

## 函数分类索引

### 一、规则模型

- `make-rule` - 创建匹配规则对象
- `rule?` - 判断对象是否为匹配规则
- `rule-type` - 获取规则类型
- `rule-attribute` - 获取规则匹配后赋予的样式属性
- `rule-context-target` - 获取规则匹配后的上下文跳转目标
- `rule-data` - 获取规则附属匹配数据
- `rule-look-ahead?` - 获取前瞻匹配标志
- `rule-first-non-space?` - 获取行首非空字符标志
- `rule-column` - 获取列限制
- `rule-event` - 获取结构事件名称（无事件时为 #f，不影响高亮）

### 二、上下文跳转

- `parse-context-switch` - 解析上下文跳转指令为操作与目标名称

### 三、规则匹配

- `match-rule` - 对文本在指定偏移处执行单条规则匹配

> 匹配结果对象（`make-match-result`、`match-result?`、`match-result-matched?`、`match-result-new-offset`）由 `(liii highlight rule-matcher)` 提供，详见该模块导览。


## 补充说明（源码注释迁移）

- `<rule>`：统一规则 record。
  - `type`: `'detect-char` | `'detect-2chars` | `'any-char` | `'string-detect` | `'word-detect` | `'keyword` | `'int` | `'float` | `'decimal` | `'hex` | `'json-escape-char` | `'json-escape-error` | `'detect-spaces` | `'detect-identifier` | `'charset-run`。
  - `attribute`: 对应的 itemData 名称（如 "Keyword"、"Normal"）。
  - `context-target`: 解析后的上下文切换指令（如 `'(stay)`, `'(pop 1)`, `'(push "XMLTag")`, `'(pop 1 "comment")`）。
  - `data`: 规则专有负载——detect-char 为 char；detect-2chars 为 `(cons char1 char2)`；any-char 为字符集合 string；string-detect 为 string；word-detect 为 `(cons word delimiters-string)`；keyword 为 `(cons keyword-set delimiters-string)`（keyword-set 为 hash-table 或 list）；int/float/detect-identifier 为 delimiters-string；detect-spaces 为 `#t`；charset-run 为 `(cons predicate-or-chars-string min-count)`。
  - `event`: 结构事件名称（string 或 `#f`），命中时通知结构流，不影响高亮。
- 解析 Kate context 字符串为结构化指令：`"#stay"` -> `'(stay)`；`"#pop"` -> `'(pop 1)`；`"#pop#pop"` -> `'(pop 2)`；`"#pop!Target"` -> `'(pop 1 "Target")`；`"#pop#pop!Target"` -> `'(pop 2 "Target")`；`"Target"` -> `'(push "Target")`。
- `do-match` 对单条规则匹配返回 match-result；约束1 为指定列、约束2 为 first-non-space 限制、核心匹配分发。IncludeRules 始终零宽匹配，只触发上下文切换。
