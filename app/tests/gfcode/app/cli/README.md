# (gfcode app cli) 测试导览

`(gfcode app cli)` 是 Pi Coding Agent 的轻量命令行入口库，直接输出帮助，
并按需加载完整 CLI 实现以加速 `gf pi --help` 启动。

## 运行测试

```bash
gf test app/tests/liii/pi/app/cli/
```

## 测试文件索引

子库测试见各自子目录：

- `auth/` — `(gfcode app cli auth)` auth 子命令参数解析与密钥管理
- `help/` — `(gfcode app cli help)` 帮助文本定义与输出
- `impl/` — `(gfcode app cli impl)` 完整 CLI 分发与程序入口
- `tui/` — `(gfcode app cli tui)` TUI 启动信息提取

## 补充说明（源码注释迁移）

- \--version：在扩展加载之前短路，直接打印版本并退出。
- \--no-guard：在扩展加载/解析之前置位，discovery 过滤掉 guard 扩展，
- 不注册 tool\_call 监听器，所有 guard 规则随之失效。
- 统一走 impl 入口：--help 也先加载扩展 registry，
- 使外部插件注册的 flags / commands 出现在帮助中。
