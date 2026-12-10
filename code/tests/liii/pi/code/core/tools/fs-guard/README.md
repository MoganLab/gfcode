# (liii pi code core tools fs-guard) 模块函数分类索引

读写守卫：把底层"失败只返回 #f / -1、不抛错"的读写原语，统一转换成 pi 风格的工具错误，
避免 edit / write / read 在无权限时静默"成功"。

错误文案对齐 pi（`packages/coding-agent/src/core/tools/*.ts`）：
`Could not <verb> file: <path>. Error code: EACCES.`

## 查看函数文档

使用以下命令查看函数文档和测试用例：
```bash
bin/gf doc "函数名"
```

## 函数分类索引

### 导出函数

- `pi-guard-access`
- `pi-guard-path`
- `pi-guard-read-text`
- `pi-guard-read-bytes`
- `pi-guard-write-text`
