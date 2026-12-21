# (gfcode view file)

通用文件读取、二进制检测与按文件类型渲染的辅助函数，供 `gf view` 直接阅读和差异阅读器 `v` 全文阅读共用。

- `read-view-file` 统一处理目录、不存在、二进制和读取异常：成功时返回清理终端控制序列后的文本，失败时返回错误描述。
- `view-file-readable?` 判断路径是否为可读的普通文本文件。
- `view-file-binary?` 扫描前若干字节，命中 NUL 即视为二进制；其余 C0 控制字符（含 ESC、DEL）不据此拒绝阅读，由 `sanitize-display-text` 清理。
- `markdown-filename?` 识别 Markdown 扩展名（.md/.markdown/.mmd，大小写不敏感），Markdown 由专用渲染器处理不走 highlight。
- `definition-for-file` 按文件名自动匹配 highlight 语法定义，无匹配返回 #f。
- `highlight-file-layout` 用 highlight 将行高亮为 ANSI 字符串并按终端宽度折行；无定义或高亮失败时回退纯文本。

```bash
gf test tests/gfcode/view/file/
```
