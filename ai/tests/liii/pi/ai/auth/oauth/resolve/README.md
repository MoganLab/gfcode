# (liii pi ai auth oauth resolve) 模块函数索引

`(liii pi ai auth oauth resolve)` 提供 OAuth 凭据的解析与透明刷新，供 `pi-resolve-provider-key` 的 oauth 分支与请求层 401 回退使用。

使用时导入：

```scheme
(import (liii pi ai auth oauth resolve))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc pi-resolve-oauth-credential-key
```

## 函数分类索引

### 凭据查找

- `pi-find-oauth-credential` - 在凭据列表中按 provider 精确匹配 oauth 凭据
  - 模块整体说明：oauth 凭据解析与透明刷新（设计文档 1402 §5.2）。落盘/清除通过注入的 `save!` / `remove!` 回调完成，避免与 `(liii pi ai auth)` 循环依赖。注：历史模块注释曾写「单进程无需文件锁」，但实际请求级刷新已由 `refresh.scm` 与 `session.scm` 引入目录锁串行化。
  - `%oauth-credential-host`：无 `region` 的旧凭据属于默认站点（`KIMI_OAUTH_DEFAULT_HOST`），不能随登录后的环境变动迁移。
- `pi-has-oauth-credential?` - 探测凭据列表中是否存在某 provider 的 oauth 凭据
  - 设计文档 1404：供 config 注入 `refresh-oauth-key` 钩子时判定（无 oauth 凭据则不注入，401 按现状失败）。

### 凭据解析与刷新

- `pi-resolve-oauth-credential-key` - oauth 凭据 → access token：未过期直接返回，过期透明刷新并落盘
  - 未过期（剩余有效期 \> 60s 缓冲）直接返回 `access`，过期则调用 `%pi-refresh-oauth-credential!` 透明刷新并落盘后返回新 `access`。
  - `%pi-refresh-oauth-credential!`（导出供 go worker 会话重求值调用链使用）：`save! : (lambda (cred) ...)`、`remove! : (lambda (provider) ...)`。刷新失败返回 `(tag . info)` 对（`catch #t` 包装）：
    - `kimi-oauth-unauthorized` 或 `oauth-invalid-refresh`（401/403/`invalid_grant` 等不可恢复错误）→ 调用 `remove! provider` 清除凭据并返回 `#f` 触发重新 `/login`（`oauth-invalid-refresh` 额外写 `pi-log-error!`）；
    - 其余失败（网络/5xx 重试用尽等）→ 保留凭据返回 `#f`，不携带失效 token 继续请求。
    - `gfcode-go-cn` 走 `pi-oauth-code-refresh`（站点取 `cred` 的 `region`），其余走 `kimi-refresh-token`；非 `gfcode-go-cn` 落盘 `save!` 异常时记录 `pi-log-error! "OAuth credential save failed"` 并返回 `#f`。
- `pi-force-refresh-oauth-credential-key` - 强制刷新（不查 expires），供请求层收到 401 后回退使用
  - 设计文档 1404：就是 `%pi-refresh-oauth-credential!` 的别名，仅省略 `expires` 判断，其余语义与 `pi-resolve-oauth-credential-key` 的过期分支完全一致（成功落盘返回新 `access`；401/403/`invalid_grant` 经 `remove!` 清除并返回 `#f`；其余失败保留凭据返回 `#f`）。
