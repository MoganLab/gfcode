# (gfcode view ansi-lines)

差异行与 Markdown 行的 ANSI 渲染与行结构校验，供 `diff` / `markdown` 等渲染
模块共用。导出均以 `%` 前缀，属 view 域内部辅助。

- `%diff-rows?` / `%markdown-rows?`：校验行结构合法后返回布尔。
- `%diff-ansi-row`：把单行差异结构渲染为带颜色的 ANSI 字符串。
- `%markdown-visual-lines`：把 Markdown 行列表按终端宽度折行渲染为可视行，
  `wrap-tables?` 为 `#f` 时表格边框行不折行。

## 设计说明

- `markdown-palette` 的 truecolor token 取自 pi-coding-agent 1.4.0
  `dark.json`，与上游配色对齐。
- `safe-row?` 要求样式区间完整且连续覆盖整行：续字节（`0x80`–`0xBF`）不能
  作为 span 起点，避免把多字节 UTF-8 字符从中间截断。
