# (liii gfsh glob) sh-glob 节点

sh-glob 节点标记「含未引用 glob 元字符的活动模式」，区分会触发 pathname
expansion 的词与引号/转义保护的字面通配符。

## 函数

- `sh-glob` - 构造 (sh-glob <pattern>) 节点
- `sh-glob?` - 判定是否为 sh-glob 节点
- `sh-glob-pattern` - 取节点内模式字符串
- `glob-metachar?` - 判断字符是否为 glob 元字符（* ? [）
- `word-has-active-glob?` - 判断字面字符串是否含 * ? 或有效 [...] 模式
