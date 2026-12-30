# (liii pi code modes) 运行模式聚合测试

`(liii pi code modes)` 聚合重导出各运行模式的入口能力（print/json 模式、流程编排与应用模式解析）。

本目录存放跨子库的运行模式集成测试，各子库的单函数测试位于对应子目录。

使用时导入：

```scheme
(import (liii pi code modes))
```

## 子库导览

- `config/` - `gf pi config` 配置 TUI
- `output/` - print 模式结果输出
- `flow/` - Agent 会话流程编排
- `interactive/` - 交互式 TUI 模式

## 补充说明（源码注释迁移）

- `dispatch-pi` 保持原四参数接口 `(dispatch-pi parsed mode initial-msg rest-msgs)`，内部解析并增强配置后委托给五参数的 `dispatch-pi-with-config (parsed cfg mode initial-msg rest-msgs)`；调用方（如 app 域 CLI）已注入 `gfcode-version` 等配置时可直接复用后者，避免二次解析。
- verbose 面向人类：不回放投影/历史消息，只展示本次会话的实时事件。独立扩展 flow（如 `--code-review`）即使默认模式为 interactive 也必须交给 dispatch-pi，不能在启动 TUI 后绕过 flow；默认用 verbose 实时展示事件，避免脚本/管道场景长时间无输出。
