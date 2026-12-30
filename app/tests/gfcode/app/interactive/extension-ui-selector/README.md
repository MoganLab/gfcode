# (gfcode app interactive extension-ui-selector)

- `extension-ui-escape-disabled-p-test.scm`：`extension-ui-escape-disabled?` 识别带 `((escape . #f))` 的扩展选择器，普通组件与 `#f` 返回 `#f`。
- `extension-ui-escape-no-abort-p-test.scm`：`extension-ui-escape-no-abort?` 识别带 `((escape-no-abort . #t))` 的选择器，该类选择器按 Esc 回传 `#f`、显示自定义 `escape-hint`（如 `Esc back`），主循环消费 Esc 而不触发全局 abort。
