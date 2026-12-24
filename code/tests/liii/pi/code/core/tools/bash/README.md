# (liii pi code core tools bash) 模块函数分类索引

bash 工具：命令执行与输出捕获。

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
bin/gf doc "函数名"
```

## 函数分类索引

### 导出函数

- `pi-bash-schema`
- `pi-execute-bash`
- `pi-bash-prepare`
- `pi-bash-format-result`
- `pi-find-bash-path`
- `pi-truncate-bash-output`
- `pi-bash-clean-output`
- `PI_MAX_TIMEOUT_SECONDS`


## 补充说明（源码注释迁移）

- 哨兵值用于区分"关键字未提供"与"显式传入 `#f`"。
- 上游 Bash 工具按 100ms 节流发送累计输出快照。同步路径与异步路径（async-bash.scm）对齐的尾部滚动窗口大小：仅保留用于展示/清理/截断的尾部内容，避免大输出或持续输出命令把全文无上限累积在内存里导致 RSS 单调上涨直至 OOM。
- 对齐上游 `bash-executor appendText`：`sanitizeBinaryOutput(stripAnsi(rawText)).replace(/\r/g, "")`，即剥 ANSI（CSI+OSC）、删控制字符、删 `\r`、保留 `\t\n`。
- 基于 `(liii subprocess)` 公开的 `run-streaming-chunks` 实现流式执行：stdout/stderr 合并到同一管道，按原始字节块收集输出，按 100ms 节流回调累计文本快照。返回 `(values 清理后的尾部文本 退出码 累计总行数)`，超时强杀时退出码为 -1；`check-abort` 谓词为真时杀进程树并返回退出码 -2（aborted）。
- 后台流式执行：累计文本保留原始字节的尾部滚动窗口（`%output-tail-chars`），回调与返回值都是清理后的窗口文本；另以 `total-bytes`/`total-lines` 计数器记录全量规模供结算截断提示使用，不再依赖全文长度（对齐 async-bash.scm）。
- 清理只在通过 100ms 节流后才执行（高频字节块不触发挥霍性的全量清理，否则大输出流式时 CPU 会飙升）；每次对窗口内容重新清理，跨块不完整转义序列在下一帧自愈（等效上游 `splitIncompleteAnsiSuffix`）；结算路径只做一次全量清理（clean 同时用于最终帧与返回值）。
- 滚动窗口使内存占用有上界（O(window) 而非 O(总输出)），`string-append` 也只在窗口规模上发生，消除无上限累积导致的 OOM。
- 结算只做一次全量清理：clean 同时用于最终帧与返回值，不再经 `send-update!` 先清理一遍（中止/完成路径曾双次全量清理，MB 级输出时数百毫秒到秒级）；最终帧仅在文本自上帧变化时发射（与 `send-update!` 的变化门控一致）。较早的行可能已从尾窗丢弃，截断提示采用流式累计的总行数；若尾窗不以换行结尾，最后一条不完整行单独计为 1 行（与 async-bash.scm 的 `%make-outcome` 一致）。
- 结算格式化：输入为已清理文本（各执行路径自行完成唯一一次全量清理，流式路径在 `%run-bash-streaming`、捕获路径在调用点），此处只做截断与错误状态拼装，不再重复清理。流式路径已维护累计总行数（尾窗可能丢弃了较早的行），传入以使截断提示展示真实行数范围，对齐 async-bash.scm。
