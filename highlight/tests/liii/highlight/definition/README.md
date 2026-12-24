# (liii highlight definition) 模块函数分类索引

`(liii highlight definition)` 提供了语法定义模型及其解析加载能力。

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc liii/highlight/definition "函数名"
```

## 函数分类索引

### 一、上下文定义

- `make-context-def` - 创建上下文定义对象
- `context-def?` - 判断对象是否为上下文定义
- `context-def-name` - 获取上下文定义的名称
- `context-def-attribute` - 获取上下文默认应用属性
- `context-def-line-end-context` - 获取行尾跳转目标上下文
- `context-def-fallthrough-context` - 获取未匹配时跳转目标上下文
- `context-def-rules` - 获取上下文规则列表

### 二、语法定义

- `make-definition` - 创建语法定义对象
- `definition?` - 判断对象是否为语法定义
- `definition-name` - 获取语法定义的语言名称
- `definition-extensions` - 获取语法定义匹配的文件后缀列表
- `definition-contexts` - 获取所有上下文定义列表
- `definition-item-datas` - 获取所有 itemData 映射表
- `definition-initial-context-name` - 获取初始上下文名称
- `definition-find-context` - 按名称查找上下文定义
- `definition-item-data-def-style` - 查找 itemData 的默认样式名

### 三、定义加载与解析

- `definition-structures` - 获取语义结构集合（segments 解析结果，缺省为空）
- `parse-definition-json` - 从 JSON 对象解析整套语法定义
- `load-syntax-definition` - 根据语言名称从 highlight/resources/syntax/\*.json 文件加载语法定义
- `load-definition-for-file` - 根据文件名自动查找并加载匹配的语法定义


## 补充说明（源码注释迁移）

- `<context-def>`：单个上下文 record。
- `<definition>`：完整语法定义 record。`contexts` 为 `(("ContextName" . <context-def>) ...)`；
  `item-datas` 为 `(("ItemName" . defStyleName) ...)`；`structures` 为 `<structure-set>` 语义切分声明，缺省为空、高亮行为不变。
- 解析单个结构声明对象为 `<structure-definition>`。JSON 数组/列表 → 字符串列表，其他值 → 空列表。
- 解析顶层 segments 对象，返回 `(structure-set . engine-events)`。汇总所有规则声明的事件名（去重）。
- 结构引用的 begin/end 事件列表。
- 交叉校验：结构引用的 begin/end 事件必须由规则或引擎声明；声明的事件必须被某个结构使用；children 引用存在的结构名。`engine-events` 为引擎特殊结构（如 fenced code）发出的事件名列表。
- 资源目录定位：本文件位于 `<domain>/liii/highlight/definition.scm`，资源目录为 `<domain>/resources/syntax`。库加载时用 `(liii sys)` 的 `library-file` 捕获自身源文件的绝对路径并缓存，运行期不受 cwd 变化影响；不直接依赖 goldfish 私有 glue。候选资源目录优先用加载期缓存的绝对路径，未命中时退回 cwd 相对探测。
- 定位 `highlight/resources/syntax/<name>.json` 路径；列出该目录下所有语法定义文件；按语言标识或文件名自动查找并加载匹配的语法定义。
