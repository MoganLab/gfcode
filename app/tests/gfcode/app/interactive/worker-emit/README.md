# (gfcode app interactive worker-emit) 模块函数索引

`(gfcode app interactive worker-emit)` 提供Worker 事件发射器，负责将会话事件转换并发送至 TUI 事件通道。

使用时导入：

```scheme
(import (gfcode app interactive worker-emit))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- 安全带超时的事件发送，防止 channel 堵塞导致 worker 永久卡死
- 错误结算辅助：stopReason=error 的 assistant 消息返回应上屏的错误文本
- （errorMessage 缺省或空白时兜底 "Error"，对齐上游 errorMessage || "Error"），
- 非 error 结算返回 #f
- 返回 (剩余缓冲 . 完整行列表)，由事件桥统一投递并更新闭包缓冲。
- 无条件投递块结束信号：UI 据此关闭当前卡片，
- 下一个块（下一 turn 或 interleaved）的行落到新卡片
- 返回 (新 thinking-line-buffer . 新 text-streamed?)
- 将 agent 会话事件翻译为 TUI 卡片事件并投递到 event-chan（生产与测试共用）
- context-window：可为数字（当前模型上下文窗口 Token 数）、
- 过程（返回本次有效窗口，随 effective-cfg 动态变化）或 #f。
- 随 message\_usage 事件投递给前端用于换算上下文占比。
- all-in-one 实际节点上报的窗口覆盖：只作用于发出它的那一次
- all-in-one 请求；后续 effective-cfg 改变时随 agent\_settled 清除，
- 避免污染普通模型或另一条链的 usage
- provider 流式 thinking 与正文增量：
- thinking 跨增量缓冲按行投递；正文增量即时投递；块结束发结束信号
- 工具开始：立即创建 pending 卡片，并记录参数供结束事件查找
- 流式部分结果：保留调用 id，主线程据此更新原卡片
- 工具执行完成
- 消息回复完成
- 若本条消息未通过 text\_delta 流式输出（如测试或非流式返回），兜底整段投递
- 错误结算（对齐上游 message\_end 渲染 errorMessage）：
- stopReason=error 时转为 error 卡片事件，保证用户可见；
- 扩展命令续轮（defer-settlement）期间不得用普通 error
- 事件提前结束任务，改为 extension\_command\_error 让任务队列
- 只在整条命令结算时释放
- 上下文重建（自动压缩）：通知前端占比转为未知
- all-in-one 交接完成：携带当前实际节点（provider model thinking-level）
- 实际节点窗口仅用于本次请求的 usage 换算，优先级高于本次 effective-cfg
- 的模型窗口；切换模型后随 agent\_settled 清除，避免污染普通模型
- 重试提示，转为卡片而非污染终端
- 显式思考等级被节点能力收敛：一次状态卡片，不进会话消息
- 每轮复位流式状态。worker job 可能还要执行扩展续轮，不能提前释放队列。
- 同时清除 all-in-one 实际节点窗口覆盖，避免污染下一条消息
