# (liii pi code core tools bash process)

`pi-run-command-chunks` 按块回传命令输出。超时返回 `#f`，中止返回 `aborted`；在 POSIX 上清理仍在运行的派生命令，包括 gfsh 创建的新进程组。


## 补充说明（源码注释迁移）

- gfsh 的每个外部命令都可能另建进程组；只杀根进程组会留下孙进程。先暂停父进程，避免枚举期间再 fork。仅沿实际父子关系向下清理。
