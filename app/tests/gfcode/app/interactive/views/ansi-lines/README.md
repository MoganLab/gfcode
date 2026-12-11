# (gfcode app interactive views ansi-lines) 模块函数索引

- `%diff-rows?`：校验逻辑行的大小、文本安全性、样式和字节边界。
- `%diff-visual-lines`：先折叠逻辑行，再生成受控前景色并按终端列宽折行。
- `%diff-card-rows`：在视觉行外铺上卡片背景；`%diff-theme-revision` 标识屏幕行缓存使用的主题版本。

```bash
gf test app/tests/liii/pi/app/interactive/views/ansi-lines
```
