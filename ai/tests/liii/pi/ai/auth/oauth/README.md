# (liii pi ai auth oauth) OAuth 测试导览

## 模块组成

- `ai/liii/pi/ai/auth/oauth/authorization-code.scm` — gfcode-go-cn OAuth 授权码与 PKCE 协议，回调监听由上层实现
- `device-flow/` — 设备码流程
- `kimi-coding-oauth/` — Kimi 设备码授权
- `resolve/` — OAuth 凭据解析
- `store/` — OAuth 凭据存储

运行测试：

```bash
gf test ai/tests/liii/pi/ai/auth/oauth/
```

### 刷新（refresh.scm）

- `refresh.scm`（导出 `%save-oauth!`、`%refresh!`、`%refresh-for-request`）：
  - `%refresh!` 中传给 exchange 的 `opt-env` 约定为 `(env-alist)`（即 `'((name . value) ...)` 外层再包一层列表），不能直接把 `env-alist` 传入，否则下游会把首个环境变量 pair 当作完整 alist 交给 `assoc`。`save!` 更新内存 store 并落盘 `refresh` / `expires`；`remove!` 在 `remove-invalid?` 为真时同时清内存与盘上条目。
  - `%refresh-for-request`：每次新请求解析 key。配置副本可共享 store，但 store 不依赖配置身份；未过期（剩余有效期 \> 60s 且未被 `rejected-key` 拒绝）直接返回 `access`，过期时持目录锁（`.oauth-refresh-lock`，`mkdir` 抢占，最多轮询约 30s）透明刷新并替换内存中的完整凭据，解锁后再触发 `notify!`（异常静默忽略）。
