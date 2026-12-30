# (liii pi code core tools async-bash) 模块函数索引

直接派生并轮询 bash/gfsh 子进程，复用 bash 工具的参数校验、gfsh 安全检查、
输出清理和截断逻辑。

```scheme
(import (liii pi code core tools async-bash))
```

## 设计

### 解决的问题

串行 bash 在父进程内阻塞执行，一条慢命令卡住整个工具批次。本库把
「派生—轮询—清理」抽成独立生命周期：start 派生后立即返回，调用方
（并行执行器 runner）可把一批 bash 全部先启动，轮询间隙穿插执行
其他快工具。子进程就是被执行的命令本身（bash 模式 `bash -c`；
gfsh 模式为跑 gfsh 的 gf 解释器），不额外套解释器、不创建任务目录
或结果文件，abort/超时可直接清理实际进程树。

### 生命周期

```
start ──→ <async-bash> record ──→ poll 循环 ──→ (done ...) ──→ close!
  │                                  │
  └─ (immediate error-text)          └─ 'running（继续轮询）
     校验失败，不派生进程
```

- **start**：`pi-bash-prepare`（与串行同一实现）完成参数校验、gfsh
  解析/安全检查、argv 构造；失败返回 `(immediate error-text)`，
  错误文本与串行完全一致。成功 `process-spawn`（stdin null、
  stdout/stderr 合流 pipe）并记录 deadline、输出缓冲、节流状态。
- **poll**：单次非阻塞推进，返回 `'running` 或
  `(done text is-error? clean-text)`；结果经 `pi-bash-format-result`
  格式化，超时/中止/截断文案与串行一致。
- **close!**：终止存活进程树并释放句柄；catch 保护、幂等可重入，
  重复清理/异常中清理均安全。落定后与 abort 清理路径都应调用。

### poll 如何决定结果

每轮先读取最多 16 块输出（每块至多 64 KiB），再用 `process-poll`
检查主进程。主进程退出后，后台子进程仍可能通过继承的管道持续写入。
此时每轮额外读取最多 64 块或 1000 ms，每读完一块就检查中止信号和
本批时间。达到任一限制时，用 `process-poll-io proc 0` 查看是否还有
可读数据。这个检查不消耗下一块输出。

1. 主进程已退出，管道已到 EOF 或当前没有可读输出时，按真实退出码
   返回。即使最后一块恰好用尽配额，或读完时收到了中止信号，也保留
   命令的退出结果。后台进程只持有管道却不写入时，无需等待它关闭。
2. 主进程仍在运行，或退出后还有输出待处理时，先判断中止（-2），
   再判断作业超时（-1）。两者都未发生时返回 `'running`，让并行执行器
   推进同批其他工具，再继续读取。

### 输出与节流

- `on-update` 每 100 ms 最多触发一次，且要求文本有变化。返回最终结果
  时补发尚未上报的尾窗。
- 原始输出只保留最后 100 Ki 个字符。总字节数和行数在读取时累计，
  截断提示使用完整总行数。全量输出不会落盘。

### 进程清理

- 主进程仍在运行时，调用 `process-kill-tree proc :timeout 0` 立即终止
  进程树，再用 `process-wait proc 500` 等待最多 500 ms。
- 主进程退出后，向 `process-kill-tree` 传入已退出的进程对象会直接返回。
  在 POSIX 上，只有排空时仍有可读输出且作业中止或超时，才使用
  `process-pid` 取得原进程组号。通过 `/bin/sh` 的 `kill` 向负的组号发送
  SIGKILL，限制辅助命令最多运行 1 秒。这样不会向可能已被复用的正 PID
  单独发信号。正常完成和重复 `close!` 均不向进程组发送信号。
  自行调用 `setsid` 等方式脱离原进程组的子进程不在此范围内。
- Windows 沿用 subprocess 的 Job Object 和句柄关闭机制。

## 函数索引

- `pi-async-bash-start` - 校验参数并异步启动命令
- `pi-async-bash-poll` - 非阻塞读取输出并检查完成、abort、超时
- `pi-async-bash-close!` - 终止存活进程并释放进程句柄
- `pi-async-bash-proc` - 读取底层 process，供生命周期测试检查
- `async-bash?` - 判断对象是否为异步 bash 作业记录
