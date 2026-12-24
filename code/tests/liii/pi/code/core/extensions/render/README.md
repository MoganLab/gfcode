# (liii pi code core extensions render)

工具渲染与自定义组件协议记录的单元测试。

从仓库根目录运行：

```bash
gf test code/tests/liii/pi/code/core/extensions/render
```

- `make-tool-render-context-test.scm` - 工具渲染上下文记录字段与缺省值
- `make-extension-component-test.scm` - 扩展组件记录的 render/input/mouse/invalidate/cursor
- `make-extension-custom-request-test.scm` - 通用 custom UI 请求与响应记录


## 补充说明（源码注释迁移）

- 工具渲染上下文：对齐上游 `ToolRenderContext`，承载调用参数、执行状态与共享状态。state 由宿主按工具调用 ID 维护，render-call 与 render-result 共享同一实例。invalidate 通知宿主重绘当前工具行。
- 工具结果渲染选项：对齐上游 `ToolRenderResultOptions`。
- 扩展主题：对齐上游 `Theme`，仅暴露命名配色角色访问，不让插件依赖应用主题常量。`fg` 是 `(role text) -> styled-text` 的过程。
- 扩展组件：对齐 `(liii tui component)` 的契约，但以记录形式跨模块传递，避免插件 import app。render 接收 width 返回行列表；handle-input 接收按键；handle-mouse 接收鼠标事件；invalidate 标记脏区；cursor-position 返回 `(row col)` 供宿主对齐硬件光标（IME 预编辑定位）。
- 命名组件工厂：插件加载时在前台会话注册，工具执行经通道只传工厂名与可序列化参数，前台解析工厂后调用 make 构造组件。source 为插件来源标记（如扩展库名），供调试与卸载。
- 通用 custom UI 请求：跨通道消息，仅携带请求 ID、工厂名与可序列化参数。reply 是前台会话内的回答通道，不跨通道传输。通用 custom UI 响应：前台结算后回传结果，按 ID 关联请求。
