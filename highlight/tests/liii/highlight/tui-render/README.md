# (liii highlight tui-render) 模块函数分类索引

`(liii highlight tui-render)` 提供了将语法高亮分词结果渲染为 ANSI 24 位真彩色终端转义字符串的能力。

## 查看函数文档

使用以下命令查看函数文档和测试用例：
```bash
gf doc liii/highlight/tui-render "函数名"
```

## 函数分类索引

### 一、ANSI 转义前缀构造
- `style->ansi-prefix` - 根据样式条目构造 24 位真彩色 ANSI 转义前缀

### 二、终端着色渲染
- `render-spans-to-ansi` - 将单行 spans 渲染为带 ANSI 颜色的字符串
- `highlight-line-to-ansi` - 单行语法高亮并直接渲染为 ANSI 字符串
- `highlight-text-to-ansi` - 整段多行文本高亮渲染为 ANSI 字符串


## 补充说明（源码注释迁移）

- ANSI 转义前缀构造使用 24 位真彩色（`\x1b;[38;2;R;G;Bm`），同时支持 bold、italic、underline。
- 合并相邻且样式相同的 spans：highlighter 逐字节消耗无规则匹配的文本（如 UTF-8 中文每个字节一个 span），若逐个着色多字节字符会被转义前缀/重置码从中间打断，终端无法解码显示。先按 itemData 解析出样式名并合并相邻同样式 span，既保证字节序列连续也减少转义序列数量。返回 `'((offset length style-name) ...)`；取 span 的源定义优先用 span 自带的（嵌入子语言）否则用外层 def；与前一个 span 相邻且同样式合并长度。
- 将单行 spans 序列渲染为带 ANSI 颜色的完整字符串，查主题得到样式。
- `highlight-line-to-ansi` 单行高亮便捷函数返回 `(values rendered-line next-state)`。
- `highlight-text-to-ansi` 整段文本高亮为带 ANSI 颜色的字符串。
- `highlight-text-to-ansi/state` 携带跨段状态的多行渲染返回 `(values rendered next-state)`，与逐行语义一致但状态可跨调用延续，供流式渲染适配器分段使用（多行字符串/注释跨段不丢失上下文）。与 highlighter 的 `split-text-lines` 同语义保留末尾空行。
