# (gfcode app interactive kimi-login-attempt) 模块函数索引

Kimi OAuth 登录尝试状态机，导出均以 `%` 前缀属 app 域内部使用。

- `%begin-kimi-attempt!` / `%kimi-oauth-login-worker` / `%cancel-attempt!` - 登录尝试控制

## 补充说明（源码注释迁移）

- 后台 worker：设备授权 → device_code 事件 → 轮询 → done 事件。
- 取消探测：主线程 Esc 时向 cancel-chan 发信号（非阻塞探测）
