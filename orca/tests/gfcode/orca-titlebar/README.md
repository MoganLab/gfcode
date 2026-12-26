# (gfcode orca-titlebar) extension 单元测试

验证 `orca/gfcode/orca-titlebar.scm` 导出的 `extension` 工厂与标题文本构建。

从仓库根目录运行：

```bash
gf test orca/tests/gfcode/orca-titlebar
```

- `extension-test.scm` - 标题文本构建、状态映射、无副作用加载、hook 失败容错

## 设计说明

Orca titlebar 扩展根据会话生命周期事件更新终端标题，让 Orca 面板能从标题观察到
working/idle 状态。标题格式与 Orca 管理的 TypeScript Pi 扩展
`orca-titlebar-spinner.ts` 保持一致：闲置 `π - <session> - <cwd>`，工作
`π ⠋ - <session> - <cwd>`。`<session>` 取自会话文件名（去掉 `.jsonl` 后缀），
`<cwd>` 取当前工作目录名。

仅在检测到 Orca 面板环境（`ORCA_PANE_KEY`）时激活；非 Orca 环境保持原有行为，
不修改终端标题。标题通过 ANSI OSC 序列 `\x1b]2;<title>\x07` 写到 stdout，
写入失败只记录日志，绝不抛出。

由于 gfcode 的扩展事件未暴露 `ui_prompt_start/ui_prompt_end`，且 Scheme 侧无轻量
定时器，本扩展只做静态状态标题（无逐帧动画、无 needs-input 标记）；逐帧动画与
needs-input 标记由 Orca 侧的标题扩展负责，此为已记录边界。
