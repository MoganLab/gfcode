# (liii pi ai auth oauth device-flow) 模块函数索引

`(liii pi ai auth oauth device-flow)` 提供 RFC 8628 设备码通用轮询循环，翻译自上游 pi 的 `pollOAuthDeviceCodeFlow`。

使用时导入：

```scheme
(import (liii pi ai auth oauth device-flow))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc pi-device-flow-poll
```

## 函数分类索引

### 轮询

- `pi-device-flow-poll` - 设备码轮询循环，返回 complete 的 value，失败/取消/超时抛错
  - 对应上游 pi 仓库 `packages/ai/src/auth/oauth/device-code.ts` 的 `pollOAuthDeviceCodeFlow`。gfcode 无 `AbortSignal`，取消靠 `cancelled?`（`#f` 或零参谓词）谓词，由 TUI 组件层置位。
  - `poll` 结果协议（对应 pi 的 `OAuthDeviceCodePollResult`）：`(pending)` | `(slow_down [interval-seconds])` | `(failed message)` | `(complete value)`。`failed` 时抛 `'kimi-oauth-error`（携带 `message` 或 `"Device flow failed"`）；取消时抛 `'kimi-oauth-cancelled`。
  - 间隔参数（RFC 8628）：未给或非正数 `interval-seconds` 回退 5 秒（§3.2）；最小轮询间隔 1000ms；`slow_down` 时服务端给了正数新 `interval` 就采信（对齐 pi：WSL/VM 时钟漂移下只靠客户端累加会永远提前轮询），否则按 §3.5 加 5 秒。
  - 取消与睡眠：分片睡眠粒度 0.1s，每片醒来检查 `cancelled?`（取消响应 ≤ 0.1s），任一片间发现取消即抛错。
  - `wait-before-first-poll?` 对齐 pi 的 `waitBeforeFirstPoll`（Kimi 流程首轮先等一个 interval）。
  - 超时消息：若过程中出现过至少一次 `slow_down`，超时抛 `PI_DEVICE_FLOW_SLOW_DOWN_TIMEOUT_MESSAGE`（提示 WSL/VM 时钟漂移），否则抛 `PI_DEVICE_FLOW_TIMEOUT_MESSAGE`。

### 常量

- `PI_DEVICE_FLOW_CANCEL_MESSAGE` - 取消消息
- `PI_DEVICE_FLOW_TIMEOUT_MESSAGE` - 超时消息
- `PI_DEVICE_FLOW_SLOW_DOWN_TIMEOUT_MESSAGE` - slow\_down 超时消息
  - 文案提醒：WSL 或 VM 环境中时钟漂移会导致客户端过早轮询，需同步或重启 VM 时钟后重试。
