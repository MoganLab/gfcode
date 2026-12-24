# (liii pi code core tools truncate) 模块函数分类索引

输出截断：行数/字节/单行长度配额。

## 查看函数文档

使用以下命令查看函数文档和测试用例：
```bash
bin/gf doc "函数名"
```

## 函数分类索引

### 导出函数

- `PI_DEFAULT_MAX_LINES`
- `PI_DEFAULT_MAX_BYTES`
- `PI_GREP_MAX_LINE_LENGTH`
- `pi-byte-length`
- `pi-format-size`
- `pi-truncate-line`
- `pi-split-lines`
- `pi-truncate-head`
- `pi-truncate-tail`
- `pi-trunc-result`
- `pi-trunc-result?`
- `pi-trunc-result-content`
- `pi-trunc-result-truncated`
- `pi-trunc-result-truncated?`
- `pi-trunc-result-truncated-by`
- `pi-trunc-result-total-lines`
- `pi-trunc-result-total-bytes`
- `pi-trunc-result-output-lines`
- `pi-trunc-result-output-bytes`
- `pi-trunc-result-first-line-exceeds-limit?`
- `pi-trunc-result-first-line-truncated`
- `pi-trunc-result-last-line-partial?`
- `pi-trunc-result-last-line-truncated`
- `pi-trunc-result->alist`


## 补充说明（源码注释迁移）

- 字节长度按原始字节统计（`string->byte-vector`），不再经 `string->utf8`：工具输出与文件内容可能含非法 UTF-8 字节（GBK 输出、二进制、被截断的多字节序列），`string->utf8` 遇非法字节会抛 value-error 使整次工具调用失败（read 的截断统计、并行 bash 的 async-bash 字节计数都走这里）。合法字符串的字节数与 `string->utf8` 完全一致。
