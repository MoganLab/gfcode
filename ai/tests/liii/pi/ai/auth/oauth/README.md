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
