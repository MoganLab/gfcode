# (liii pi code core tools parallel) 模块函数索引

`pi-make-parallel-runner` 构造 agent 并行批次的默认执行器。bash 直接
子进程并发；其他工具在父进程执行；write/edit 按规范化目标路径排队。
runner 只接收 preflight 通过的 ready 条目，并按完成顺序调用 settle。
