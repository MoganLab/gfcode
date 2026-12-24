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

### poll 的落定优先级

先 `process-poll` 取真实退出码——已退出则补读管道残留后按退出码
落定；只有进程仍存活才依次判 abort（code -2）、deadline（code -1）。
顺序不可倒置：否则「命令已退出但 abort 恰在此后到达」会被误判为
中止/超时。

### 限读与节流

- 每轮 poll 最多读 `%OUTPUT-CHUNKS-PER-POLL` = 16 块（每块至多
  64KiB）就返回，让外层有机会检查退出/abort/超时——持续狂输出的
  命令（`while true; do printf ...; done`）不会饿死超时检查。
- on-update 回调按 100ms 节流且文本有变化才触发；落定时兜底补发
  最终尾窗。原始输出只保留至多 100Ki 字符的滚动尾窗，较早内容
  会被丢弃；总字节/行数流式累计，截断提示使用完整总行数。
  全量输出落临时文件不在当前实现范围内。

### 清理委托 subprocess

清理统一 `process-kill-tree proc :timeout 0` + `process-wait 500`：

- `:timeout 0` 表示无优雅缓冲期，abort/超时语义下立即 SIGKILL；
  清理耗时上界约 500ms（wait 兜底）。
- 平台机制由 subprocess 库承担：POSIX 基于独立进程组广播（spawn
  的子进程自成组，gfsh 派生的外部命令默认继承），Windows 基于
  Job Object 级联关闭。本库自身无平台分支、无外部辅助命令
  （不依赖 kill/pgrep 二进制）。
- `process-kill-tree` 对已退出进程幂等返回，close! 再以 catch
  保护，双重保证重复清理安全。
- 命令主动 setsid 脱离进程组的场景不在本库管辖（属 subprocess
  层课题）；串行 bash/process 的手写清理路径同样存在此边界。

## 函数索引

- `pi-async-bash-start` - 校验参数并异步启动命令
- `pi-async-bash-poll` - 非阻塞读取输出并检查完成、abort、超时
- `pi-async-bash-close!` - 终止存活进程并释放进程句柄
- `pi-async-bash-proc` - 读取底层 process，供生命周期测试检查
- `async-bash?` - 判断对象是否为异步 bash 作业记录


## 补充说明（源码注释迁移）

- 每轮最多读取 16 * 64KiB，持续输出也必须返回外层检查退出、abort 和超时。读空哨兵用唯一对象区分"未传预算"与"显式传 `#f`（不限预算）"。较早的行可能已从尾窗丢弃，截断提示采用流式累计的总行数。
- abort/超时语义：无优雅期立即强杀整组（POSIX 进程组广播 / Windows Job Object，平台差异由 subprocess 库承担）。
- budget 为每轮最多读取的真实数据块数；`#f` 表示不限，读到 EOF 为止。EOF 不消耗预算，避免空轮询烧光配额后丢弃管道内剩余数据。返回 `'running` 或 `(done text is-error? clean-text)`。
- 进程已退出：优先以真实退出码落定，避免被在此之后到达的 abort 信号或已过期的 deadline 误判为中止/超时。退出后管道中仍可能有未取走的数据：不限预算排空到 EOF（read 非阻塞，管道读尽即停），保证快速退出的大量输出不被 16 块配额截断丢弃。
