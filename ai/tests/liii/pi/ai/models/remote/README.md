# 远端模型列表

从仓库根目录运行 `gf test ai/tests/liii/pi/ai/models/remote/`。五家解码测试仅依赖 JSON 样例。`pi-fetch-remote-models` 测试通过注入传输验证凭据类型、重试次数、批次校验和最后一次请求的快照，不需要本地模型目录。

## 各 provider 解码约定

- `minimax-cn`：使用 Anthropic 兼容模型列表端点（`GET https://api.minimaxi.com/anthropic/v1/models`），Coding Plan 订阅 Key 与按量付费 Key 共用同一端点；请求头使用 `Authorization: Bearer`（由 `%catalog-get` 发送）。列表接口只提供模型身份（id/display_name），全目录共用同一套本地规格字段。
- `qwen-token-plan-cn`：DashScope compatible-mode 返回的模型行只携带身份字段；`project` 保留本地配置的协议（protocol）、地址（baseUrl）与思考格式（thinking format），绝不采用远端下发的这些字段。
- `gfcode-go-cn`：写入本地模型配置 JSON 时用 `json-set` 替换已有键；显式预留本地 schema 标记（`'("$schema" . null)`），绝不复制服务端返回的 `$schema` 值。
- `http.scm`（`%catalog-get`）安全与兼容性细节：curl 通过 **stdin 读取含密钥的请求头**（`--header @-`，stdin 内容为 `Authorization: Bearer <key>`，同时校验 key 非空且每个字符严格在 32~126 ASCII 可打印范围内以防注入额外 header），不把 API key 放在命令行 argv 中以免被 `ps` 泄漏；同时禁用用户 `curlrc`（`-q`/`--disable`）与 URL globbing（`-g`），避免用户本机配置或 URL 花括号改变请求行为。
