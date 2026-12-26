# (gfcode orca-agent-status) extension 单元测试

验证 `orca/gfcode/orca-agent-status.scm` 导出的 `extension` 工厂与 Orca hook
坐标/请求体构建逻辑。

从仓库根目录运行：

```bash
gf test orca/tests/gfcode/orca-agent-status
```

- `extension-test.scm` - 扩展加载、坐标解析、请求体构建、事件名映射、hook 失败容错

## 设计说明

Orca agent-status 扩展把 gfcode 的会话生命周期事件
（session_start、before_agent_start、agent_start、agent_end、agent_settled）
通过异步 HTTP POST 上报到 Orca 的 agent hook 端点
（`http://127.0.0.1:<port>/hook/pi`），让 Orca 能观测 ready/working/idle 状态。

仅在检测到 Orca 面板环境（`ORCA_PANE_KEY`）时激活；非 Orca 环境保持原有行为，
不产生任何全局副作用。Hook 坐标优先取自 `ORCA_AGENT_HOOK_ENDPOINT` 指向的
环境文件（`KEY=VALUE` 行，兼容 `set KEY=VALUE`），回退到进程环境变量
`ORCA_AGENT_HOOK_PORT/ORCA_AGENT_HOOK_TOKEN/ORCA_AGENT_HOOK_ENV/
ORCA_AGENT_HOOK_VERSION`。请求体与 Orca 管理的 TypeScript Pi 扩展
`orca-agent-status.ts` 保持一致：
`{paneKey, launchToken, tabId, worktreeId, env, version,
payload:{hook_event_name, session_id, session_file, model, ...extra}}`。

`session_id` 取自会话文件头（`read-session-id`），`session_file` 取自扩展上下文
的 `session-id` 字段，`model` 取自上下文 extra 中的 `get-request-model`
`（`provider/id` 形态）。所有上报均为同步 `http-post`（localhost hook 正常响应在毫秒级，
2 秒超时仅作失败兜底），hook 失败只记录日志，绝不抛出，保证不会拖垮 agent
主循环（`pi-emit!` 的 listener 容错再加一层）。同步而非异步是为了保证 `agent_end`
等结束事件在进程空闲前可靠送达 Orca hook。
