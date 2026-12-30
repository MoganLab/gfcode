# (gfcode app cli impl) 测试导览

`(gfcode app cli impl)` 是 Pi Coding Agent 命令行的延迟加载实现库，
承载 `run-pi` / `run-goldpi` / `read-all-stdin` / `main` 的真实逻辑。
外层 `(gfcode app cli)` 仅作为轻量导出口，按需 `eval` 进入本库以加速 `--help` 启动。

## 运行测试

```bash
gf test app/tests/liii/pi/app/cli/impl/
```

## 测试文件索引

- `run-pi-test.scm` — `run-pi`：剥离命令前缀、分发子命令、帮助回退与错误码
- `run-goldpi-test.scm` — `run-goldpi`：`run-pi` 的别名入口
- `read-all-stdin-test.scm` — `read-all-stdin`：从标准输入读取完整字符串
- `main-test.scm` — `main`：程序入口绑定存在性（`exit` 行为由 `run-pi` 覆盖）

## 补充说明（源码注释迁移）

- 启动恢复用的会话文件：--continue 取目录内最新会话（与 worker 同源）
- \--resume 的会话枚举：与 --continue 共用逻辑，配置首次使用时解析并缓存
- 跨会话 Arrow Up 历史来源；--no-session/--no-prompt-history 时为 #f
- 上下文窗口：页脚左下角上下文占比的容量分母
- \--continue 复用目录内最新会话：app 未持有 session-file，
- 在此按同一解析入口补齐可见历史（只读，不改写会话文件）；
- 显式 session-file（--resume 的选择结果）已在 make-pi-app 内重建过，不重复重建
- 扩展通知的 arm 在 worker 会话内进行（pi-tui-agent-worker 体内）：
- go 起的 worker 是独立 s7 会话，主线程 arm 的全局槽位对 worker 不可见
- 非交互主流程在 `dispatch-pi` 前复用 `%resolved-cfg` 解析并增强配置，注入 `gfcode-version`（`pi-version`）后调用 `dispatch-pi-with-config`，保证非流式、流式及重试请求与交互 worker 使用一致的 User-Agent。
- 全部扩展层（内置 + gf 配置 + agent + 项目）由 default-extension-registry
- 的 initializer（ensure-extensions-loaded!）按 discovery 仲裁一次性加载，
- 同名只加载胜出副本；此处不可再补加载用户层，否则 append 型注册
- （listeners / prompt-injectors / validators / augmenters）会重复挂载。
- gf pi link \[--local|-l\] \<本地扩展目录\>：把本地扩展源码目录链接到
- 用户级 \~/.gf/gfcode/<name> 或项目级 .gf/gfcode/<name>，供开发联调。
- gf pi config：ranger 风格三列配置 TUI。
- 按 q 退出 = 配置完成，直接进入 pi 交互界面；Esc/Ctrl+C = 直接退出。
