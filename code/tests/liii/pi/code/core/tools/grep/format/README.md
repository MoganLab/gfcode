# (liii pi code core tools grep format) 模块函数分类索引

grep 工具输出格式化。

## 查看函数文档

使用以下命令查看函数文档和测试用例：
```bash
bin/gf doc "函数名"
```

## 函数分类索引

### 导出函数

- `%format-grep-matches`
- `%skipped-files-notice`
- `%grep-empty-result`


## 补充说明（源码注释迁移）

- 有文件读不出来时明确告知：静默跳过会让"无匹配"掩盖真实失败。没有匹配结果时，期间有文件读不出来就必须说明，不能谎报 No matches found。
