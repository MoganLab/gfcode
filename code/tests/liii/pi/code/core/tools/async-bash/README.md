# (liii pi code core tools async-bash) 模块函数索引

直接派生并轮询 bash/gfsh 子进程，复用 bash 工具的参数校验、gfsh 安全检查、
输出清理和截断逻辑。abort/超时直接清理实际命令的进程树，不创建临时脚本。

- `pi-async-bash-start` - 校验参数并异步启动命令
- `pi-async-bash-poll` - 非阻塞读取输出并检查完成、abort、超时
- `pi-async-bash-close!` - 终止存活进程并释放进程句柄
- `pi-async-bash-proc` - 读取底层 process，供生命周期测试检查
