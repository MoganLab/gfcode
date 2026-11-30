# (liii pi code core tools bash gfsh)

gfsh 执行支持模块，负责查找可执行文件路径、命令语法解析与安全审查、子进程调用参数构造。

## 库接口

```scheme
(import (liii pi code core tools bash gfsh))
```

- `pi-find-gf-path` - 探测当前环境可用的 gf 路径
- `current-pi-bash-gfsh` - 控制是否统一使用 gfsh 执行 bash 的参数对象
- `pi-gfsh-parse-and-check-safety` - 解析命令语法并执行安全沙箱审查
- `pi-make-gfsh-exec-argv` - 构造执行 gfsh 的子进程参数列表
