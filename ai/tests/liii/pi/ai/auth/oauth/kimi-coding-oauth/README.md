# (liii pi ai auth oauth kimi-coding-oauth) 模块函数索引

`(liii pi ai auth oauth kimi-coding-oauth)` 实现 Kimi Code OAuth2 设备码登录（设备授权、轮询换 token、刷新），翻译自上游 pi 的 `kimi-coding.ts`。

端点为 `{host}/api/oauth/device_authorization` 与 `{host}/api/oauth/token`（RFC 8628 设备授权 + `refresh_token` 刷新），access token 作 Bearer 用于 `api.kimi.com/coding`。默认国内 host 为 `auth.kimi.com`；海外站点 `auth.kimi.ai` 的账号体系与国内不互通（见上游 pi issue #9819）。

使用时导入：

```scheme
(import (liii pi ai auth oauth kimi-coding-oauth))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc kimi-oauth-login
```

## 函数分类索引

### 设备授权

- `kimi-device-authorize` - 发起设备授权请求
- `kimi-device-authorization-p` - 设备授权记录谓词
- `kimi-device-authorization-device-code` - 取 device\_code
- `kimi-device-authorization-user-code` - 取 user\_code
- `kimi-device-authorization-verification-uri` - 取验证 URL
- `kimi-device-authorization-verification-uri-complete` - 取含 user\_code 的验证 URL
- `kimi-device-authorization-interval-seconds` - 取轮询间隔
- `kimi-device-authorization-expires-in-seconds` - 取过期秒数

### 轮询与刷新

- `kimi-poll-token` - 轮询 token 端点直到完成
  - `notify` 收到 `device_code` 事件：`(device_code user-code verification-uri-complete interval expires)`。
  - 单次轮询 `%kimi-poll-once` 把 HTTP 响应映射为 device-flow 四态协议：
    - HTTP ≥ 500 → `(failed ...)`；
    - HTTP 2xx 且含 `access_token` → 解析为凭据返回 `(complete cred)`（解析失败转 `(failed msg)`）；
    - `error` 为 `authorization_pending` → `(pending)`；`slow_down` → `(slow_down interval-or-false)`；`expired_token` → `(failed "Kimi Code device authorization expired. Please restart login.")`；`access_denied` → `(failed "Kimi Code login was denied.")`；其他错误 → `(failed ...)` 附状态码与 `error`/`error_description`。
- `kimi-refresh-token` - 用 refresh\_token 刷新 access token
  - 429 / 5xx / 网络错误（status 0）指数退避重试最多 3 次（间隔 1s / 2s / 4s）。
  - HTTP 401/403 或 `error` 为 `invalid_grant` 时抛 `'kimi-oauth-unauthorized`，调用方据此清除凭据并提示重新 `/login`；其余失败抛 `'kimi-oauth-error`。
- `kimi-oauth-login` - 完整登录：设备授权 → notify → 轮询换 token
  - 返回 `pi-credential` oauth 记录；`region` 仅在 env 覆盖 host（与默认 host 不同）时记录，默认 host 不写 `region`（设计文档 1402 §7）。
  - `%kimi-parse-token-response`（内部导出，供 go worker 调用链）：对应 pi `parseTokenResponse`，要求非空 `access_token`、非空 `refresh_token` 及正的有限 `expires_in`（秒），`expires` 取毫秒 epoch（当前毫秒时间 + `expires_in * 1000`）。go worker 会话只能看到导出绑定，worker 调用链上的助手须导出（对齐 tui interactive worker 的导出缘由）。
  - `kimi-device-authorize` 的设备授权记录（对应 pi `DeviceAuthorization`）中：`interval` 非正数或非有限数回退 5 秒，`expires_in` 非正数或非有限数回退 15 分钟。
- `kimi-oauth->auth` - 凭据 → 请求头

### Host 与常量

- `kimi-oauth-host` - 解析 OAuth host（env 覆盖 \> 默认国内 host）
  - 优先级：`KIMI_CODE_OAUTH_HOST` \> `KIMI_OAUTH_HOST` \> 默认 `https://auth.kimi.com`，并去掉尾部斜杠（对应 pi `getOauthHost`）。`opt-env` 为 variadic 环境变量列表 `'((name . value) ...)`，内部取出裸 alist 传给 `lookup-env-var`。
- `KIMI_OAUTH_CLIENT_ID` - Kimi Code OAuth client id
- `KIMI_OAUTH_DEFAULT_HOST` - 默认国内 OAuth host

## 设计补充

- URL 信任策略：`%kimi-trusted-http-url`（内部导出）仅信任 `http://` / `https://` 绝对 URL 且不含 `< #\space` 控制字符。登录流程会把服务端返回的 `verification_uri` / `verification_uri_complete` 交给浏览器打开，必须挡掉 `file:` 等自定义协议与控制字符；这里比上游 pi `trustedHttpUrl` 更严格（含控制字符直接拒绝）。
- 表单 POST：`%kimi-post-form`（内部导出）以 `application/x-www-form-urlencoded` 提交、30s 超时；网络错误/超时通过 `catch #t` 归一为 `status-code = 0` 的响应对象，交由调用方按状态分类。
- `kimi-oauth->auth`：对应 pi `toAuth()`，要求 `pi-credential-oauth?`，返回 `'(("Authorization" . "Bearer <access>"))`，与 openai-completions 的 `openai-build-headers` 等价。
