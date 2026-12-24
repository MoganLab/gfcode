# (liii pi code core tools write) 模块函数分类索引

write 工具：写入文件内容。

## 查看函数文档

使用以下命令查看函数文档和测试用例：
```bash
bin/gf doc "函数名"
```

## 函数分类索引

### 导出函数

- `pi-write-schema`
- `pi-execute-write`


## 补充说明（源码注释迁移）

- 目标已存在且只读 / 无权限 / 被占用时，底层只返回 -1，必须转成工具错误。
