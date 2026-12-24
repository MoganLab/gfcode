# OAuth 请求会话

运行 `gf test ai/tests/liii/pi/ai/auth/oauth/session/` 验证 store 复用、锁内重读、解锁后回调和站点匹配。协议错误和持久化场景另见 `code/tests/e2e/oauth-token-test.scm` 与 `code/tests/e2e/model-catalog-sync-test.scm`。

## 内部约定

- `%session-key` 的 `expected` 参数用于把 Kimi 目录同步任务绑定到选定的登录身份：持有锁时会重新读取校验该登录身份。
