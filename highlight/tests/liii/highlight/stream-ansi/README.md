# (liii highlight stream-ansi) 模块函数分类索引

结构事件到 ANSI 文本的渲染适配器：只渲染完整行，跨段高亮状态延续，EOF 时交付尾行。

## 查看函数文档

```bash
gf doc liii/highlight/stream-ansi "函数名"
```

## 函数分类索引

- `make-ansi-structure-emitter` - 构造 ANSI 渲染适配器。
- `ansi-structure-emitter?` - 判断适配器对象。
- `ansi-structure-emitter-feed!` - 渲染结构流原文账本的新增完整行。
- `highlight-port-to-ansi-streaming` - 端口级流式高亮（按块读取，结构事件驱动输出）。


## 补充说明（源码注释迁移）

- 结构事件 → ANSI 文本适配器。只渲染完整行（以 `\n` 结尾），不完整尾行留待后续，避免在行中切断关键字/标识符；跨段高亮状态延续，多行字符串/注释跨段不丢失上下文。`final?` 为 `#t`（EOF）时连不完整尾行一起渲染，不补换行。
- 渲染 piece（完整行集合，含末尾换行或不完整尾行）。事件回调渲染结构流原文账本的新增完整行；`final?` 时含尾行。末尾换行单独交付：piece 去掉末尾 `\n` 后渲染，避免 split 产生的末尾空行多补一个换行。
- 端口级流式高亮：按块读取输入端口，结构事件驱动 ANSI 输出。不等整个文件，已确定的完整行即时渲染。chunk-size 默认 8192 字符；可选第二个参数为自定义输出过程（如限速 sink）。EOF 时渲染尚未交付的尾行（无末尾换行）。
- 模式化流式高亮：char 按语义 token（高亮 spans 合并后的单元）交付逐 token 计费；block 按语义结构片段交付（默认）每片段计费一次。`emit-block` 接收完整 ANSI 片段文本回调，`emit-char` 复用 `emit-block` 逐 token。
- 把一段已渲染 ANSI 文本按语义 token 拆分交付：样式前缀 + 原文 + reset 为一个 token 单元；裸文本各成单元。前缀起点找到对应 reset 整段作为一个 token；裸文本到下一个转义或结尾。
- 通用行级 block 解析器：匹配器与边界全部来自 syntax JSON，不判断语言名，也不内置任何语言的列表或 fence 标记。
