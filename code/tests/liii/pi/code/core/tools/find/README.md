# (liii pi code core tools find) 模块函数分类索引

find 工具：按名字模式查找文件。

## 查看函数文档

使用以下命令查看函数文档和测试用例：
```bash
bin/gf doc "函数名"
```

## 函数分类索引

### 导出函数

- `pi-find-schema`
- `pi-execute-find`


## 补充说明（源码注释迁移）

- `git ls-files` 失败时：退出码 128 表示"不在 git 仓库中"，此时回退到文件系统遍历是正确的（没有 .gitignore 语义可遵守）；其它失败说明 .gitignore 无法生效，若静默回退就会谎报"respects .gitignore"，故按统一策略抛工具错误。
- 模型偶尔用 `1000.0` 这类浮点形式表示数量，统一规范化为整数。
