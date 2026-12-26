# (gfcode orca-prefill) extension 单元测试

验证 `orca/gfcode/orca-prefill.scm` 导出的 `extension` 工厂与预填注入逻辑。

从仓库根目录运行：

```bash
gf test orca/tests/gfcode/orca-prefill
```

- `extension-test.scm` - 预填文本读取、注入回调、一次性注入语义、hook 失败容错

## 设计说明

Orca prefill 扩展会话启动时把 Orca 预填文本注入编辑器，让 worker 在 Orca 面板
首次 ready 后即可携带初始输入。仅在检测到 Orca 面板环境（`ORCA_PANE_KEY`）
时激活；非 Orca 环境保持原有行为。预填文本取自环境变量 `ORCA_PI_PREFILL`，
读取后立即从进程环境中删除，避免会话重载时重复注入。

注入通过扩展上下文 extra 中的 `ui` 回调的 `set-editor-text` 方法实现，对应
`app/gfcode/app/interactive/extension-ui.scm` 中 `make-extension-ui` 新增的
`set-editor-text` 分发与 `handle-extension-ui!` 的 `set-editor-text` 分支，
最终调用 `editor-set-text!` 设置 TUI 编辑器文本。注入失败（无 ui 回调、回调抛错、
文本为空）只记录日志，绝不抛出。由于 gfcode 扩展事件未暴露 `session_start` 的
`reason` 字段，本扩展仅在首次 `session_start` 注入一次（与删除环境变量的语义
等价），不区分 startup/reload/new/resume。
