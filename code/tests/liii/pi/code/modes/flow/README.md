# (liii pi code modes flow) 模块函数索引

`(liii pi code modes flow)` 负责非交互（脚本）模式的会话流程：构造系统提示词、
落盘首轮用户消息、以解析出的超时驱动 Agent 主循环，并以 JSON 行输出事件
（对齐上游 pi 的非交互运行模式）。TUI 交互模式的后台 Worker 也复用同一
会话流程，通过 `session-file` 参数跨消息保持上下文连续。

使用时导入：

```scheme
(import (liii pi code modes flow))
```

## 1\. 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc run-session-flow
```

## 2\. 函数分类索引

### 提示词与落盘

- `prepare-system-prompt` - 构造系统提示词（合并 CLI 覆盖、追加提示与项目上下文）
- `persist-initial-user-msg!` - 将首轮用户消息追加落盘到会话文件

### Agent 循环与事件输出

- `run-agent-loop-with-timeout` - 以解析出的超时与轮数上限驱动 Agent 主循环
  （普通 Provider 与 all-in-one 的分发按每次请求的 effective-cfg 动态判断）
- `emit-json-event` - 将事件序列化为 JSON 行写入标准输出

### 会话流程

- `run-session-flow` - 单会话模式运行一轮对话并回调结束处理
- `run-compact-flow` - 手动压缩最近一次会话（可继续本轮请求）

## 3\. 模块在调用链中的位置

`gf pi` 命令按运行模式分发（`liii pi code modes` 的 `dispatch-pi`），本模块承担
其中三种非交互模式的会话流程主体：

| 模式    | 触发条件                 | emit                         | 结束处理                |
| ------- | ------------------------ | ---------------------------- | ----------------------- |
| print   | `--print` / 管道输入输出 | `#f`（无事件）               | 输出最终 assistant 文本 |
| verbose | `--verbose` / 非 TTY     | 实时事件渲染                 | 输出退出码              |
| json    | `--mode json`            | `emit-json-event`（JSON 行） | 返回 0                  |

interactive（TUI）模式不经过 `dispatch-pi`：前台 App 把用户消息投递给后台
Worker，Worker 同样调用本模块的 `run-session-flow`（`session-file` 复用同一
会话文件），因此本模块的行为对交互模式同样生效。

## 4\. run-session-flow 会话流程

一次 `run-session-flow` 调用的完整生命周期：

```
解析配置与技能
   │
   ▼
定位会话文件（新建 / --continue / --resume / TUI 复用 session-file）
   │
   ▼
投影会话历史（有旧会话时）→ 合并投影状态（模型、思考等级）
   │
   ▼
逐条消息循环：initial-msg + rest-msgs
   │  ├─ 追加 user 消息并落盘
   │  ├─ 构造压缩选项（compactor）
   │  ├─ run-agent-loop-with-timeout 驱动 Agent 主循环
   │  └─ Agent 结束后增量落盘全部新消息
   ▼
on-finish 回调（由模式决定：输出文本 / 退出码 / 通知 TUI）
```

关键点：

- **单会话模型**：`initial-msg` 与 `rest-msgs` 属同一会话文件，前一条消息的
  回复自动成为后一条的上下文（对齐上游 pi 单会话模型）。
- **投影状态合并**：恢复会话时，`pi-resolve-session-state` 把会话记录中保存
  的模型与思考等级合并进 cfg，保证恢复后的首轮请求与上次会话一致。
- **逐条落盘**：每条消息开始前落盘 user 消息，Agent 结束后落盘增量回复；
  压缩发生时（见第 6 节）compactor 内部自行落盘，state 向量同步推进。

## 5\. run-agent-loop-with-timeout 请求分发

本函数把解析出的超时、轮数上限与压缩选项装配进 Agent 主循环，并提供两类
测试注入口（`probe-fn` / `request-fn`）。核心职责是**请求分发**：把 Agent
循环发来的 Provider 请求路由到正确的适配器：

```
Agent 主循环（每次新请求）
   │  config 已是本次 effective-cfg
   │ （由 agent 层的 prepare-request 钩子解析，见其模块文档）
   ▼
本次 provider == "all-in-one" ？
   ├─ 是：pi-all-in-one-request-stream（注入 agent emit 上报实际节点）
   └─ 否：request-fn（测试注入）或 pi-request-provider-stream（默认）
```

- **按本次请求动态判断**：普通 Provider 与 all-in-one 的分发不能在 run 启动
  时按初始 provider 固化——运行中在普通模型与 all-in-one 之间切换（经
  `prepare-request` 钩子）时，后续请求仍进入正确适配器。
- **临时模型覆盖**：每次请求先由 `prepare-request` 取得普通模型，再应用扩展的临时链或指定模型。覆盖不写回 Worker 的普通选择；切换供应商时重新派生认证、协议和模型元数据。
- **all-in-one 的 emit 注入**：把 agent 的 emit 回调写进请求配置，供 all-in-one
  适配器上报实际物理节点（footer 显示当前节点）。
- **探活参数**：`probe-fn` 透传给 all-in-one 适配器做节点探活，测试可注入。

## 6\. 自动压缩的接入点

`run-session-flow` / `run-compact-flow` 经 `pi-make-compaction-option`（见
`(liii pi code core compaction flow)` 模块）构造压缩选项，Agent 循环在每轮
请求前调用 compactor。与本模块相关的两点：

- compactor 执行时解析最新 effective-cfg：运行中切模后，压缩窗口与摘要请求
  的模型/认证随本次生效配置同步，不固定为会话开始时的初始模型。
- 压缩发生后，上下文由投影入口统一重建，state 向量同步推进，后续落盘与
  上下文占比计算基于压缩后的历史。

## 7\. 相关模块

| 模块                                  | 职责                                                       |
| ------------------------------------- | ---------------------------------------------------------- |
| `(liii pi agent loop)`                | Agent 主循环引擎（ReAct 循环、事件、prepare-request 钩子） |
| `(liii pi code core compaction flow)` | 自动压缩选项构造与压缩窗口解析                             |
| `(liii pi code modes output)`         | print / verbose 模式的结果输出                             |
| `(liii pi code modes verbose)`        | verbose 模式的实时事件渲染                                 |
| `(liii pi code all-in-one request)`   | all-in-one 链路的请求适配器                                |
| `(liii pi code core session-manager)` | 会话文件落盘与投影                                         |


## 补充说明（源码注释迁移）

- 导出仅为单测接缝：`run-session-flow` 内部总会 `bind-extension-runtime`（runtime 的 `%bind` 无条件合并 `extension-write`/`extension-saved?`），无扩展运行时的回退分支在整轮流程里走不到，只能直接调用本函数覆盖。
- 会话总时长限制：CLI 参数优先缺省回落 cfg 再缺省 0（不限制）。skills 未传入时自行加载（独立调用场景），会话内由 `run-session-flow` 一次性加载后下传复用。
- 构造请求分发过程：普通 Provider 与 all-in-one 的分发必须在每次请求时按本次 effective-cfg 动态判断，而不是在 run 启动时按初始 provider 固化，保证运行中在普通模型与 all-in-one 之间切换时仍进入正确适配器。Agent 层的 `prepare-request` 钩子已在调用本 request-fn 前解析最新 effective-cfg 并作为 config 传入，此处只需按本次 provider 决定分发路径。把 agent emit 注入给请求适配器用于上报实际节点。
- 恢复场景的上下文由投影入口统一产出（1205）；同时返回投影状态（1201-12）供恢复时合并会话记录的模型与思考等级。Keep parent links but suppress pending messages until delivery。
- 投影诊断非空时写 stderr，与压缩摘要输出通道一致不吞掉降级原因。
- 落盘本回合新增消息：扩展运行时提供 `extension-write` 时走它（维护 leaf/父链）；无扩展运行时（如 `%settle-turn!` 的只读子流程、手工构造的 cfg）两个键缺失，`pi-cfg-ref` 返回 `#f` 直接调用会 type-error 并丢掉本回合落盘。故对齐 `compaction/flow.scm`：先 `procedure?` 守卫，缺失时退回 `persist-new-messages!` 写 extension-file（`#f` 时不写）。
- 消息的 stop-reason（无则 `#f`）兼容 record 与 JSON alist 两种形态；toolResult/user 等 record 非 alist 不能对其调 assoc（type-error）。
- 本轮是否被用户中止（ESC）：扩展 agent_end（如 TPS）只需内存 usage 不依赖落盘可提前于 persist 触发，让 TPS 在 ESC 后尽快上屏而非等待会话落盘完成。abort 后仍可能因扩展排队消息而续轮，提前触发期间的落盘顺序由 `%settle-turn!` 的写入闸门保证。
- 两种中止形态：流式期间 ESC 最后一条 assistant 的 stop-reason 为 "aborted"；工具执行期间 ESC assistant 仍是 "toolUse"，其后跟着已产生的 toolResult（`run-agent-loop` 在轮边界探测到中止后直接返回不补 aborted 消息），需结合 `pi-aborted?` 信号识别。
- 结算一轮扩展 agent_end 与落盘的先后顺序：abort（ESC）时扩展（如 TPS）只需内存 usage 不依赖落盘可先于 persist 触发以缩短 ESC -> TPS 延迟；但 agent_end 钩子可能通过 ctx 追加会话条目（`send-message!`/`send-user-message!`/`append-state!`），若本回合消息此时尚未落盘扩展条目会插到它们之前落盘链顺序与内存消息顺序不一致恢复会话时回放顺序随之错乱。故提前触发期间给扩展写入装一道闸门：钩子一旦写会话先把本回合消息落盘再放行扩展条目；只读钩子不受影响仍先于 persist 触发。运行时未提供闸门（无扩展运行时）时退回"先落盘再触发"的稳妥顺序。幂等落盘：闸门重入（`%persist-runtime!` 自身也走 extension-write）时不再重复写。
- 会话文件覆盖（TUI worker 复用同一文件）时始终携带既有上下文；否则 `--continue`/`--resume` 时恢复历史。返回 `(values messages state)` state 供投影状态合并使用。session-file（可选）TUI 后台 worker 传入复用的会话文件，同一 TUI 运行内跨消息保持上下文连续（对齐 pi 单会话模型）。技能每会话只扫描加载一次逐条消息复用同一份快照。
- 恢复会话时先合并投影状态保证首轮系统提示与请求使用同一份 cfg。把会话级 jobs 文件路径注入环境供 gfsh `sh-bg` 将后台任务登记到 `~/.gf/agent/jobs/<date>_<session-id>/jobs.json`（每个对话唯一，退出清理只处理本对话登记的进程，同 cwd 并发会话互不影响）。jobs 登记是临时产物放 gfcode 自己的 `~/.gf/agent` 域不混入会话历史 `~/.pi/agent/sessions/`（那里只留 .jsonl）。无会话文件时退化为 `~/.gf/agent/jobs/jobs.json`（共享），都没有则不注入 gfsh 侧兜底 `~/.gf/shell/jobs/jobs.json`。
- 与 pi 一致在最终 assistant 响应后立即检查阈值；工具调用后的续轮已由 agent loop 的请求前 compactor 覆盖。压缩写入条目后重新投影，投影结果之后才追加本次用户消息。verbose 面向人类投影回放历史对终端阅读无意义且可能包含巨量历史文本，仅 JSON 协议模式需要完整初始回放。事件流模式（json/verbose）过程已实时展示仅结算退出码；print 模式输出最终文本。
