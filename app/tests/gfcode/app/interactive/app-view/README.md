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

## 补充说明（源码注释迁移）

- 模块级缓存：被后台交互请求临时替换的阅读器组件（#f 表示无缓存）。
- 交互模式同一时刻只有一个 app 实例，模块级状态足够。
- /view 接受参数："/view"、"/view <file>"、"/view --ref <ref>"、
- "/view -h"、"/view --help"。不带斜杠的纯文本不匹配。
- 把 /view 后面的原始参数文本拆成 gf view 的参数列表。
- 沿用 string-tokenize（与 /review 等斜杠命令一致）：
- 按空格分割、压缩连续空白、忽略引号。
- 阅读器被后台请求临时替换时，缓存非空表示处于挂起状态。
- 打开 /view 阅读：解析参数、加载内容并安装阅读器组件。
- - 帮助：flash 提示，不打开阅读器。
- - 无差异：flash 提示 "No diff."，不打开阅读器。
- - 错误：flash 提示错误信息。
- - 成功：安装阅读器组件到 active-selector。
- 后台问卷/确认请求到达时，暂存当前阅读器并释放 active-selector。
- 后台请求处理完成后恢复挂起的阅读器。
- Esc 在阅读器激活时仅关闭阅读器，不发送 abort 信号中断后台任务。
