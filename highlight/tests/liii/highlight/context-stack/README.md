# (liii highlight context-stack) 模块函数分类索引

`(liii highlight context-stack)` 提供高亮上下文栈的切换与栈顶查询工具，操作纯上下文名栈与 IncludeRules 帧，不触及高亮状态机记录。从 `(liii highlight highlighter)` 拆出。

## 查看函数文档

使用以下命令查看函数文档和测试用例：
```bash
gf doc liii/highlight/context-stack "函数名"
```

## 函数分类索引

### 一、上下文切换
- `apply-context-switch` - 按切换指令操作栈（含 IncludeRules 帧）
- `apply-context-switch-simple` - 对纯上下文名栈应用切换
- `apply-context-switch-host` - 宿主规则命中时丢弃 IncludeRules 帧并切换

### 二、栈顶查询
- `%top-context` - 取栈顶上下文与对应定义（含 IncludeRules 帧）
- `%include-frame?` - 判断栈顶是否为 IncludeRules 帧


## 补充说明（源码注释迁移）

- 上下文切换指令 `ctx-target`: `'(stay)` | `'(push "Name")` | `'(pop N)` | `'(pop N "Target")`。
- 栈：顶层可能是普通字符串上下文名，也可能是 include 帧 `(include <sub-def> <inner-stack>)`。
  - 顶层在 include 帧内：对 inner-stack 应用切换；inner 栈弹空时丢弃 include 帧回到外层。
  - 对普通（纯上下文名字符串）栈应用切换：弹出 count 个但保证至少保留底层的初始上下文。
  - 对 include 帧内部的 inner-stack 应用切换（inner-stack 全是字符串）。
- 宿主规则命中时使用：宿主规则在 include 帧内命中意味着要离开子语言，因此始终丢弃 include 帧，对外层栈应用切换。
- 取栈顶上下文与对应 def（处理 include 帧），返回 `(values cur-ctx effective-def)`。
