# (liii pi code core tools mutation-queue) 模块函数索引

提供同文件 write/edit 修改的批次内互斥队列。token 按登记顺序执行；
路径归一化覆盖不存在路径、`.`/`..`、Windows 分隔符和大小写。

```scheme
(import (liii pi code core tools mutation-queue))
```

## 路径与队列

- `pi-file-mutation-key` - 生成绝对、规范化的路径比较键
- `pi-file-mutation-acquire!` - 按顺序登记并返回 token
- `pi-file-mutation-ready?` - 判断 token 是否位于队首
- `pi-file-mutation-release!` - 完成或中止后释放 token
- `pi-file-mutation-reset!` - 清空队列，供测试隔离
