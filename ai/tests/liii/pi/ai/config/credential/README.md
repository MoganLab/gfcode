# (liii pi ai config credential)

服务商 API 凭据 `<pi-credential>` 记录与序列化原语。

## 测试命令

```bash
bin/gf test library/tests/liii/pi/ai/config/credential/
```

## 函数分类

- `pi-credential` - 构造带默认凭据类型的 `<pi-credential>` 记录
- `pi-credential?` - 判断对象是否为 `<pi-credential>` 记录
- `pi-credential-provider` - 获取服务商名称
- `pi-credential-key` - 获取 API 密钥
- `pi-credential-type` - 获取凭据类型
- `pi-credential->json` - 将 `<pi-credential>` 转为 JSON 关联列表

## 数据结构说明

- `pi-credential` 凭据记录（对应上游 pi 的 `ApiKeyCredential` / `OAuthCredential`，设计文档 1402 §5.1）：
  - `type` 为 `"api_key"`（默认，此时 `key` 字段承载 API Key 字符串）或 `"oauth"`（此时 `access` / `refresh` / `expires` 承载 OAuth token，`expires` 为毫秒 epoch 时间戳）。
  - `region` 记录登录时的 OAuth host 覆盖值（`region` 字段可选）；默认 host 不写 `region`（保持 `region` 为 `#f`），登录序列化回 `auth.json` 时（`pi-credential-to-json`）仅在 `region` 有值（即环境变量覆盖过 host）时才落盘该字段；oauth 条目序列化形状与 pi 的 `auth.json` OAuth 条目保持一致。
