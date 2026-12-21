# (gfcode view file)

`read-view-file`、`view-file-readable?` 和 `view-file-binary?` 提供通用文件读取与二进制检测，供 `gf view` 直接阅读和差异阅读器 `v` 全文阅读共用。

- `read-view-file` 统一处理目录、不存在、二进制和读取异常：成功时返回清理终端控制序列后的文本，失败时返回错误描述。
- `view-file-readable?` 判断路径是否为可读的普通文本文件。
- `view-file-binary?` 扫描前若干字节，命中 NUL 即视为二进制；其余 C0 控制字符（含 ESC、DEL）不据此拒绝阅读，由 `sanitize-display-text` 清理。

```bash
gf test tests/gfcode/view/file/
```
