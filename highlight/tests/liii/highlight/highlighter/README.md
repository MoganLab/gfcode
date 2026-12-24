# (liii highlight highlighter) 模块函数分类索引

`(liii highlight highlighter)` 提供了高亮引擎状态机核心与多行文本着色分词功能。

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc liii/highlight/highlighter "函数名"
```

## 函数分类索引

### 一、高亮状态模型

- `make-highlight-state` - 创建高亮引擎状态对象
- `highlight-state?` - 判断对象是否为高亮状态
- `highlight-state-stack` - 获取上下文状态栈列表
- `initial-highlight-state` - 获取语法定义的初始高亮状态

### 二、文本高亮处理

- `highlight-line` - 高亮单行文本并返回 spans 与下一行状态
- `highlight-text` - 高亮整段多行文本并返回各行 spans 序列
- `highlight-line-events` - 高亮单行并收集结构事件（spans / next-state / events）


## 补充说明（源码注释迁移）

- `<highlight-state>`：高亮引擎跨行状态 record。`stack` 为上下文名称列表（栈顶在 car），如 `'("string" "Level0")`。
- IncludeRules：零宽匹配，不消耗文本，切换到子语言。找不到子定义时当作不匹配，前进 1 字符避免死循环。帧形如 `(include sub-def inner-stack host-ctx host-def)`；不前进 offset、不产生 span，仅压入 include 帧。
- lookAhead 规则：不前进 offset，只切换上下文。正常规则：前进 offset 并记录 span（及可选结构事件）。没有规则匹配时检查是否有 fallthrough-context；消耗 1 个字符作为当前上下文的默认 attribute。
- 合并扫描：在 include 帧内先试宿主上下文规则（用于检测闭合标签），不中再试子定义当前上下文规则，使宿主的 `</style>` 等规则可随时跳出嵌入。frame: `(include sub-def inner-stack host-ctx-name host-def)`。先试宿主规则；不匹配试子规则；都不匹配按子上下文默认 attribute 消耗 1 字符；宿主规则命中用宿主 def 处理切换（作用于 include 帧之外）。
- 行尾：对栈顶上下文应用 line-end-context。
- 事件收集器：`#f` 表示不收集（默认零开销），否则为可变盒，命中带 event 的规则时追加 `(event-name start end meta)`。引擎特殊结构（如 fenced code）的事件非规则驱动，携带动态元数据。
- `highlight-line-with-events`：高亮单行并收集结构事件，返回 `(values spans next-state events)`；events 形式 `'((event-name start-offset end-offset metadata) ...)` 按发生顺序，metadata 为 alist（如 fenced code 的 language），规则事件为空列表。
- `highlight-line`：高亮单行，返回 `(values spans next-state)`；spans 形式 `'((offset length item-data-name) ...)`。
- `split-text-lines`：拆分文本为行列表（保留换行前内容，行尾不含 `\r` 或 `\n`）。
- `highlight-text`：高亮整段多行文本，返回 `'(((span ...) . "line-text") ...)`。
