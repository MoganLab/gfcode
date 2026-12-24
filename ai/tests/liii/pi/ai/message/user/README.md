# (liii pi ai message user) 模块函数索引

`(liii pi ai message user)` 定义用户消息 `<pi-user-message>`及其构造、访问与序列化接口。

## bashExecution 转文本格式

- 内部转换（对齐上游 pi 的 `bashExecutionToText`）：将 `bashExecution` 消息（用户在 TUI 中通过 `!cmd` 执行的命令及结果）转成注入 LLM 上下文的 user 消息文本，格式为：
  - ` Ran  `<cmd>\`\` 标题行；
  - 命令输出包裹在代码围栏中（若输出为空则写 `(no output)`）；
  - 若退出码非 0，追加一行说明非零退出码的信息，让模型知道该命令失败了。
