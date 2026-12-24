# (liii highlight stream) 模块函数分类索引

本模块实现结构事件流：按 syntax JSON 的 segments 声明产生语义结构事件，输入块只是传输单位，不构成结构边界。

## 事件形式

```text
(open name role metadata)         结构打开
(content text spans)              已确定的原文片段 + 局部高亮 spans
(close name role closed? text)    结构关闭；text 为完整原文
(error reason detail)             unexpected-close / mismatched-delimiter / unexpected-eof
```

## 语义要点

- `feed!` 块边界不是结构边界：未闭合结构保持打开，已确定正文立即处理。
- 开始标记的严格前缀在块末尾时暂存，等待后续输入判定。
- 真实换行闭合本行打开的 `line` 结构；换行符归入 content。
- `finish!` 幂等：EOF 时 line 结构正常闭合，其余按 `on-eof` 策略交付未闭合结构。
- 嵌套 close 的完整原文并入父结构累积文本。

## 查看函数文档

```bash
gf doc liii/highlight/stream "函数名"
```

## 函数分类索引

- `make-structure-stream` - 构造结构事件流（def + 事件回调）。
- `structure-stream?` - 判断结构流对象。
- `structure-stream-feed!` - 输入一个传输块，产生结构事件。
- `structure-stream-finish!` - EOF 收尾，按策略关闭未闭合结构。

## 集成测试

- `structure-stream-markdown-heading-test.scm` - markdown.json H1–H6 单行标题结构流。
- `structure-stream-markdown-code-test.scm` - markdown fenced code 多行结构流。
- `structure-stream-nested-test.scm` - 通用嵌套分隔符结构与容错。
- `structure-stream-scheme-list-test.scm` - scheme.json list 结构流。
- `structure-stream-json-container-test.scm` - json.json object/array 结构流。
- `structure-stream-cpp-delimiter-test.scm` - cpp.json brace/paren/bracket 结构流。
- `structure-stream-text-test.scm` - 原文账本与输入严格一致。


## 补充说明（源码注释迁移）

- 结构事件流按 syntax JSON 声明的语义结构产生事件。事件形式（回调参数 list）：`(open name role metadata)` 结构打开；`(content text spans)` 已确定原文片段 + 局部高亮 spans；`(close name role closed? text)` 结构关闭，text 为完整原文；`(error reason detail)` unexpected-close / mismatched-delimiter / unexpected-eof。
- 输入块只是传输单位：`feed!` 末尾不构成结构边界；真实行尾（`\n`）触发 line 结构闭合，`finish!` 触发 EOF 收尾。content 事件只交付已确定部分：可能成为开始标记前缀的行尾字符被暂存。
- 打开中的结构帧 `(definition accumulated-text)`；line-open 记录本行内打开的 line 结构（逆序）用于真实行尾闭合。原文账本只记录顶层交付（content 与最外层 close），嵌套 close 的文本已并入父结构不重复计数；已交付原文的总拼接应严格等于已消费输入。
- 合并静态与动态元数据：动态键覆盖同名静态键。打开结构时 line 结构登记到 line-open，meta 为引擎提供的动态元数据（如 fenced code 的 language）覆盖静态声明中的同名键。
- 弹出栈顶结构并交付 close 事件；子结构完整原文并入父结构累积文本保证 close 携带完整片段，最外层 close 记入原文账本。
- 关闭事件处理：匹配栈顶 end 事件则正常闭合；空栈报 unexpected-close；不匹配报 mismatched-delimiter 不弹栈。多余关闭标记原文保留为顶层 content；不匹配的关闭标记原文并入当前结构不丢失。
- 把事件应用到文本片段返回该片段消费后的剩余归属文本；piece 为事件匹配串（开/闭标记），事件之间的间隙由调用方交付 content。未声明的事件（如 fenced code 内子语言的规则事件）原文并入当前结构不丢失。
- 处理一行（不含换行符）按事件切分，间隙交付 content；事件匹配串并入当前结构或作为顶层 content。
- 交付已确定原文片段：并入栈顶结构累积文本，无打开结构时作为顶层 content 事件；spans 为整行 spans，offset 为片段起点。
- 顶层 content 合并：相邻 content 事件拼接为一条，避免逐字符输入时按传输块拆碎文本（块边界不是语义边界）；合并的增量同样记入原文账本。
- 取整行 spans 中落在 `[offset, offset+len)` 的局部 spans（偏移归零）。
- 真实行尾闭合本行打开的 line 结构（正常闭合）并交付换行符。
- 输入一个传输块拆出完整行处理，未完成尾部暂存到真实行尾。块边界不是结构边界：行级规则（keyword/Int 等）把行尾当右边界，部分行提前处理会误判标识符/数字，因此尾部统一暂存；流式输出粒度为完整行（与上游 Kate 一致）。处理一个完整行（含换行符）CRLF 的 `\r` 归入行尾。
- 尾部处置统一暂存到真实行尾或 EOF，保证行级语义不被块边界提前触发。EOF 提交暂存尾部，line 结构正常闭合，其余打开结构按 on-eof 策略交付（emit-unclosed / error-and-emit）。
