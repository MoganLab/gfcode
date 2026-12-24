# (gfcode app interactive bg-cleanup) 模块函数索引

`(gfcode app interactive bg-cleanup)` 提供退出时清理本会话后台任务（gfsh `&` 派生的 detached 进程）的逻辑：读取 `GF_SESSION_DIR` 下的 jobs.json，对合法 pid 直接调 `process-kill-tree` 回收（已退出或不存在的 PID 由库幂等处理，不使用外部命令探测），并在标准终端显示被清理的 pid 与可读命令名（登记的 bash 文本，旧版登记降级 argv；对齐上游 pi 的 `killTrackedDetachedChildren`）。

使用时导入：

```scheme
(import (gfcode app interactive bg-cleanup))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc pi-app-cleanup-bg-jobs!
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- 本对话后台登记表路径：GF\_SESSION\_JOBS\_FILE（gf pi 注入，每个对话唯一）
- 优先，退而求 GF\_SESSION\_DIR 目录下的 jobs.json；都没有则不清理。
- （gfsh 兜底到 shell 域根目录的 jobs.json 跨会话共享，退出清理
- 只应处理本对话登记的进程，故无 session 上下文时不清理。）
- 登记 pid 是否可安全回收：必须是正整数。process-kill-tree 的契约是
- positive integer；0 / 负数在 POSIX 是进程组语义（kill 0 指向调用方自身
- 进程组、-1 指向全部可信号进程），一旦进入回收就会对自身进程组广播
- 信号，可能杀掉 gf 自身乃至父 shell。浮点 pid 同样拒绝。
- 读 jobs.json 为 vector；缺失/损坏返回空 vector。
- 单行展示串：过长截断。
- argv 向量 → 单行展示串：空格连接（旧版登记无 cmd 字段时的降级）。
- 条目形状是否可处理：必须是长度 \>= 3 的 vector（pid started argv ...）。
- jobs.json 可能被截断/手写/篡改，非数组条目（数字、字符串、对象）或
- 短条目直接 vector-ref 会抛 type-error，中断整个 for-each 使其后登记
- 项全部漏杀，故先校验形状再取列。
- 条目展示串：优先用登记的可读命令名（第 5 列，bash 文本），旧版 4 列
- 登记降级为 argv 空格连接；argv 非数组（登记被截断/手写）时降级为占位
- 串 —— 展示信息缺失不得阻断回收。
- 有登记项即先显示 header 并 flush（让用户立即看到清理开始），再逐项
- 处理：合法 pid 打印 `check <pid>` 并 flush；紧接着打印
- `kill <pid>: <命令名>` 并 flush 后调 process-kill-tree（kill 行带可读
- 命令名，便于排查）；process-kill-tree 返回 #t（成功终止，含目标已退出
- 的优雅情形）则打印 `done <pid>`，异常则不打印。无登记项时静默；类型
- 不符的登记项跳过；单个 pid 回收异常不影响其余项。
- 处理单个登记项：形状不符直接跳过；其余步骤（PID 校验、展示、回收）
- 整体包 catch，保证单个条目失败不影响其余项回收。
- 合法登记项的展示与回收：check → kill（带可读命令名）→ done。
- 回收的前置条件只有 pid 合法：argv 仅用于展示，登记被截断或手写导致
- argv 非数组时也必须回收。已退出或不存在的 pid 由 process-kill-tree
- 幂等处理，无需外部命令探测。
- 退出时清理本会话后台任务：先显示 header → 逐项校验→显示→回收。
- 在标准终端执行，任何异常都不影响退出。
