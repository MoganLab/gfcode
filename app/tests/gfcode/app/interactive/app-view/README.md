# (gfcode app interactive app-view)

`/view` 交互命令：在 `gf pi` 的 TUI 内只读查看文件或 Git 差异，参数与 `gf view` 完全一致。直接在前台复用 `gfcode view reader` 构造阅读器组件，挂到 `active-selector`，不经 Agent、扩展 worker 或队列；后台任务继续运行，Esc 仅关闭阅读器。

- `pi-app-view-command?` 判定输入文本是否为 `/view` 命令。
- `pi-app-submit-view!` 解析参数并打开只读阅读器，或用 flash 提示帮助、无差异或错误。
- `pi-app-view-active?` 判定当前激活的选择器是否为阅读器。
- `pi-app-view-suspended?` 判定阅读器是否被后台交互请求临时挂起。
- `pi-app-suspend-view!` 暂存阅读器并释放 `active-selector`，供后台请求展示。
- `pi-app-restore-view!` 恢复被挂起的阅读器。
- `pi-app-handle-view-escape!` 阅读器激活时仅关闭阅读器，不发送 abort 信号中断后台任务。

```bash
gf test tests/gfcode/app/interactive/app-view/
```
