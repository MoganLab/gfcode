# (liii pi ai log) 模块函数索引

`(liii pi ai log)` 提供 pi AI 层的异常请求日志功能，在发生 429/403/5xx 等异常 HTTP 响应或网络故障时以 ERROR 级别将请求上下文及响应体原文写入日志文件。

使用时导入：

```scheme
(import (liii pi ai log))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc pi-log-dir
```

## 函数分类索引

### 日志目录与文件

- `pi-log-dir` - 返回日志存放目录路径
- `pi-log-file-path` - 返回当前日期对应的日志文件路径
- `pi-log-init!` - 初始化日志目录
- `pi-log-reset!` - 关闭日志文件端口并重置状态
- `pi-log-enabled?` - 判断文件日志是否开启

### 日志写入

- `pi-log-error!` - 以 ERROR 级别写一条日志
- `pi-log-http-error!` - 记录异常 HTTP 请求及其响应原文
- `pi-log-cli-error!` - 记录 CLI 未捕获异常并返回简要错误文本

## 设计说明与运维约定

- 日志目的与位置：异常 HTTP 请求（429/403/5xx、网络错误、流式空闲超时等）以 ERROR 级别落盘，并把服务商返回的响应体原文（JSON / SSE）**原样写入**不转义不截断，便于事后定位限流、额度耗尽与供应商故障。日志目录为 `~/.gf/agent/logs`（不存在时自动创建），按日期拆分为 `~/.gf/agent/logs/pi-YYYY-MM-DD.log`。
- 目录解析不依赖 `(liii pi code config)` 的原因：code 层已经依赖 ai 层，若反向 import code 层会形成循环依赖，因此这里直接展开 `~/.gf/agent/logs`（显式 `pi-log-init!` 时允许覆盖目录，主要供测试使用）。
- 开关与环境变量：`PI_LOG=off|0|false|no` 时关闭文件日志（默认开启）；写入失败一律静默忽略，绝不影响请求本身。内部回调设为静默回调不向 stderr 输出（因为 `(liii logging)` 默认回调会打印到 stderr 污染 TUI）。
- 状态缓存：`pi-log-init!` 幂等，确定目录后只创建一次（失败一次后不再每次请求重复尝试创建目录）。
- 与 quota 层的日志桥接：`pi-log-init!` 会把 `pi-log-error!` 经 `set-pi-quota-error-logger!` 注入 quota 判定层 —— quota 层不能反向 import 本日志库（会形成 `log -> limits -> registry -> provider -> quota` 循环依赖），改用回调注入后 quota 解析异常与其他错误写入同一份日志文件。
- 为什么不常开文件句柄（关键退出码坑，见 issue #1399）：每次写完日志立即关闭文件端口并把回调恢复为空处理器（`pi-log-reset!` 则显式关闭端口并清空目录缓存状态，供切换日志目录时使用）。原因是 s7 的 `(exit N)` 在退出钩子（exit hook）之后会先 `s7_quit` 再读退出码；若退出钩子里执行了任何 Scheme 堆分配，就可能把非 0 退出码吞成 0。让退出时 `*log-file-port*` 保持为 `#f`、退出钩子变成纯空操作，进程退出码才能保住。
- `pi-log-error!` 与 `pi-log-http-error!`：`pi-log-http-error!` 首行写请求上下文元信息（支持 `provider`、`model`、`url`、`attempt`、`max-attempts`、`retryable`、`retry-after`、`reason` 等可选关联表字段），随后用标记包裹响应体原文。`pi-log-cli-error!` 提取未捕获异常的发生位置、报错代码与堆栈落盘，并返回格式化后的简要错误文本供 CLI 输出。
