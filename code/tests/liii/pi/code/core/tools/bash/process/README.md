# (liii pi code core tools bash process)

`pi-run-command-chunks` 按块回传命令输出。超时返回 `#f`，中止返回 `aborted`；在 POSIX 上清理仍在运行的派生命令，包括 gfsh 创建的新进程组。
