# (liii pi ai auth) 模块函数索引

`(liii pi ai auth)` 提供各 AI 服务商 API 密钥与凭据的加载和解析，支持读取 `auth.json`、多级环境变量覆盖（如 `GEMINI_API_KEY`、`DEEPSEEK_API_KEY`）以及服务商别名回退。

使用时导入：

```scheme
(import (liii pi ai auth))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc pi-resolve-provider-key
```

## 函数分类索引

### 凭据加载与解析

- `pi-load-auth` - 从 auth.json 文件加载凭据列表
  - oauth 条目要求 `access` / `refresh` 为非空字符串、`expires` 为数值（毫秒 epoch）；可选 `region`（登录时的 OAuth host 覆盖值）仅在非空字符串时保留。
  - 解析时防御空对象 `{}`（`string->json` 产出 `'(())`，非 pair 的条目跳过）。
- `pi-resolve-provider-key` - 解析指定服务商的生效 API 密钥
  - 优先级：`env` API Key（非空）\> `auth.json` 条目（含 provider 别名 `zai` ↔ `zai-coding-cn`、`opencode` ↔ `opencode-go` 回退）\> oauth access 快照 \> deepseek 特殊回退（`~/.claude/settings.json.deepseek` 的 `env.ANTHROPIC_AUTH_TOKEN` → `~/.deepseek.json` 的 `api_key` → 环境变量 `ANTHROPIC_AUTH_TOKEN`）\> ollama 固定 `"ollama"`。
  - oauth 仅返回凭据快照中的 `access`（`gfcode-go-cn` 还要求 `cred` 的 `region` 等于当前 OAuth 站点，避免跨站点串用），不在启动/切模时联网刷新；请求前由 `request-oauth-key` 钩子统一检查 `expires` 并更新内存 store。
  - 尾参 `opt` 兼容三种调用形态：`(provider auth-alist)`、`(provider auth-alist env)`、`(provider auth-alist env config-dir)`（`opt` 首元素为环境 alist，第二项起为 config-dir）。
- `pi-save-auth-key` - 向 auth.json 中保存或增量更新服务商 API 密钥凭证
  - `auth.json` 落盘后自动把该 provider 合并进 `models/providers.json` 白名单，使 `/model` 与 `--list-models` 立即把该 provider 视为已启用（对齐上游 login 后 refresh catalog 的语义）。白名单写失败静默忽略，不影响已成功保存的凭证。

### OAuth 保存与清除

- `pi-save-auth-oauth!` - 保存 OAuth 凭据：写入 `{provider: {type:"oauth", access, refresh, expires [, region]}}`
  - `expires` 必须为 number 且 \> 0（否则分别抛 `type-error` / `value-error`）；`region` 为 `#f` 或非空字符串，`#f` 时不写入 `region` 字段（默认 host 不落 region，设计文档 1402 §7）。
  - 复用 `pi-save-auth-key` 的原子写策略（tmp + rename + chmod 0600）；与 API Key 登录一致，OAuth 凭据落盘后自动激活 provider 白名单，随后的 `reload_models` / `models_updated` 会让 `/model` 与 `--list-models` 立即可见。
- `pi-remove-auth-provider!` - 清除某 provider 的凭据条目
  - OAuth 刷新失败 401/403/`invalid_grant` 时调用，对应 pi Models 的凭据清除；文件不存在时直接返回路径。
