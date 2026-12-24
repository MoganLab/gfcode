# (liii pi code config) 配置解析与用户目录测试导览

`(liii pi code config)` 负责解析 `gf pi` 的命令行参数与用户配置目录：
`settings.json`、`auth.json`、`models/providers.json` 白名单以及
`models/<provider>/<model>.json` 模型目录。测试覆盖配置加载、provider
与模型解析、API key/代理选择、思考级别以及配置写回。

## 模块组成

- `code/liii/pi/code/config.scm` — 配置解析入口与公开 API
- `code/liii/pi/code/config/user-providers.scm` — provider 白名单加载与 headers 读取
- `code/liii/pi/code/config/user-catalog.scm` — 用户模型目录构建
- `code/liii/pi/code/config/user-models.scm` — 模型元数据加载与字段合并
- `code/liii/pi/code/config/model-files.scm` — `models/<provider>/<model>.json` 定位与枚举
- `code/liii/pi/code/config/user-fs.scm` — 用户配置文件读写
- `code/liii/pi/code/config/settings.scm` — settings.json 解析
- `code/liii/pi/code/config/thinking.scm` — 模型思考能力与可用级别查询
- `ai/liii/pi/ai/auth/oauth/site.scm` — gfcode-go-cn provider OAuth 站点读取与 URL 校验
- `code/liii/pi/code/config/catalog/` — 目录专用凭据、模型读取、合并和提交

## 运行测试

```bash
bin/gf test code/tests/liii/pi/code/config/
```

## 测试文件索引

- `resolve-pi-config-test.scm` — `resolve-pi-config`：默认配置、命令行覆盖
- `resolve-pi-config-env-test.scm` — 环境变量污染隔离
  README.md 是该测试目录的导览，不含 `pi-oauth-site` 的测试条目；该测试放在 oauth-site 子目录，因此归属符合目录约定。- `resolve-pi-config-user-catalog-test.scm` — 用户目录驱动的 provider/模型路由
- `resolve-pi-config-headers-test.scm` — provider/model headers 合并与 CLI 配置注入
- `headers/pi-resolve-request-headers-test.scm` — 请求头模板解析、校验与环境变量插值
- `resolve-goldpi-config-test.scm` — `resolve-goldpi-config` 别名
- `resolve-active-tools-test.scm` — 生效工具列表计算
- `config-worker-registry-test.scm` — worker 配置注册
- `gf-get-config-dir-test.scm` — `gf-get-config-dir` 目录选择
- `pi-cfg-config-dir-test.scm` — 从 cfg 读取配置目录
- `pi-cfg-provider-api-test.scm` — provider 协议标识选择
- `pi-cfg-provider-proxy-test.scm` — provider 级代理选择
- `pi-resolve-proxy-url-test.scm` — 全局代理 URL 解析
- `thinking/pi-model-available-thinking-levels-test.scm` — 模型可用思考级别
- `thinking/pi-model-supports-thinking-p-test.scm` — 模型是否支持思考级别
- `pi-missing-credential-msg-test.scm` — 凭证缺失提示
- `augment-pi-config-test.scm` — 扩展 augmenter 增强配置


## 补充说明（源码注释迁移）

- 1404：切模/reload 后按 provider 重同步 oauth 401 刷新钩子。`pi-get-agent-dir` 已下沉至 `(liii pi code core tools read)`，此处经 import 再导出。`gf-get-config-dir` 同样下沉至 `(liii pi code core tools read)` 以打破 `discovery` -> `config` -> `cli args` -> `discovery` 的循环导入（此处经 import 再导出）。
- JSON 配置文件目录：`settings.json` / `auth.json` / `models/providers.json` / `models/`（provider 与模型配置）/ `models-store.json` / `web-search.json` 等所在目录。优先级：显式目录参数 > `GF_CONFIG_DIR` > `PI_CODING_AGENT_DIR` > `~/.gf/agent`。返回绝对路径（path 对象），不影响默认会话目录 `~/.pi/agent/sessions`。
- 从 cfg 中取 JSON 配置文件目录（path 对象）：优先 config-dir 缺失时回退 agent-dir。从用户配置目录取 provider 层声明的 `httpProxy`（`models/<provider>.json`）。
- 生效代理：`--proxy` > provider 文件 httpProxy > `HTTPS_PROXY`/`ALL_PROXY` > settings.json。全局代理链：`--proxy` > `HTTPS_PROXY` > `ALL_PROXY` > settings.json httpProxy。
- 有效默认基础集 = 内置默认 + 注册表中声明 `:default-active?` 的扩展工具（去重、保持顺序；reg 缺省动态取当前/默认注册表，传 `#f` 同样动态取）。动态取当前注册表与 `with-extension-registry` 切换语义保持一致。
- 按指定 provider/model 取协议标识（会话内 `/model` 切换后调用）：模型级 api 优先于 provider 级，未传 model-id 时保持原 provider 级查询语义。按指定 provider 重算生效代理（会话内 `/model` 切换后调用）：模型级 api 优先于 provider 级，无模型条目时回退 provider 文件。返回待恢复的默认选择（仅交互启动允许同步目录缺失默认模型，不能替用户改选）。
- JSON 配置文件目录固定 `~/.gf/agent`（不再回退 `~/.pi/agent`）。模型目录来自用户配置（`models/providers.json` 白名单 + `models/` 下的 provider 与模型文件），白名单外的 provider/模型不可用。provider 级代理 `--proxy` > `models/<provider>.json httpProxy` > `HTTPS_PROXY`/`ALL_PROXY` > settings.json httpProxy。
- 尾参 config-dir 为 oauth 凭据过期时透明刷新的落盘目录。per-model 覆盖 `settings.modelThinkingLevels["provider/modelId"]`，生效级别 CLI > per-model > 全局默认 > 默认级别（medium），最后按模型可用级别收敛（对齐上游 resolve 顺序与 clamp）。模型文件里可声明 api（如 deepseek 走 openai-completions），未声明时回退 provider 级配置；provider 文件的 baseUrl 与 `models/<provider>/<model>.json` 的 baseUrl 由 `user-models.scm` 的 `%compose-model` 按字段合并，模型文件优先。
- 1404：若 provider 在 auth.json 有 oauth 凭据，注入 `refresh-oauth-key` 钩子供请求层收到 401 后强制刷新重试一次；无 oauth 凭据不注入（非 oauth provider 的 401 按现状失败）。钩子返回新 access / `'unauthorized` / `#f`。
- 应用扩展注册的 config augmenter：内置/用户扩展经此注入 `request-key`/`rotate-key` 等钩子（CLI dispatch 与 TUI worker 共用）。空选择只用于启动界面和本地操作，请求使用最新已激活的目录快照。凭证缺失时返回用户可读提示消息，否则返回 `#f`（CLI 报错与 TUI 卡片共用）。
