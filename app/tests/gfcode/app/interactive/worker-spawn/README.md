# worker-spawn

`worker-spawn` 负责 TUI 后台 worker 的启动结果轮询。

`go` 的前导 import 发生在目标函数执行之前；函数体内的 `catch` 无法处理
此阶段的失败。这里使用 `spawn-task/source` 的结果 channel，将启动失败交给
TUI 主线程并写入 `pi` 日志，长期运行的 worker 不会被轮询阻塞。
自 Goldfish 18.11.87（`goldfish-version` 下限）起前导失败始终回传
`(error tag args)` 结果信封，无需能力探测或回退普通 `go`。
库加载时会校验运行时的 `(version)`，低于 18.11.87 直接抛出 `version-error`
并给出可读信息，而不是在调用 `spawn-task/source` 时以未绑定变量崩溃。

## 补充说明（源码注释迁移）

- 在 TUI 主线程轮询。只消费已经完成的 worker 结果；长期运行的
  worker 不会被等待或阻塞。前导 import 失败也会得到一个 error 结果。
