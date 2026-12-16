# (liii pi code core tools mutation-queue) 模块函数索引

提供同文件 write/edit 修改的批次内互斥队列。调用方按批次创建队列对象，
token 按登记顺序执行；路径归一化覆盖不存在路径、`.`/`..`、Windows
分隔符和大小写。

```scheme
(import (liii pi code core tools mutation-queue))
```

## 路径与队列

- `pi-make-file-mutation-queue` - 创建空队列对象，批次间互相隔离
- `pi-file-mutation-key` - 生成绝对、规范化的路径比较键
- `pi-file-mutation-acquire!` - 向队列按顺序登记并返回 token
- `pi-file-mutation-ready?` - 判断 token 是否位于队首
- `pi-file-mutation-release!` - 完成或中止后释放 token
