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
- `pi-guard-read-text`
- `pi-guard-read-bytes`
- `pi-guard-write-text`


## 补充说明（源码注释迁移）

- 早失败预检：mode 取 `'R_OK` 或 `'W_OK`。文本读取 `path-read-text` 失败返回 `#f` 转 `#f` 工具错误；二进制读取 `path-read-bytes` 失败返回 `#f` 转工具错误；写入 `path-write-text` 成功返回写入字节数、失败返回 -1。
