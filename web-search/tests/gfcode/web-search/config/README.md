# (gfcode web-search config) 模块函数分类索引

`(gfcode web-search config)` 提供联网搜索配置的读取与解析能力，覆盖 provider、API Key、基础 URL、模型标识与代理地址。

使用时导入：

```scheme
(import (gfcode web-search config))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc pi-load-web-search-config
gf doc pi-resolve-web-search-provider
gf doc pi-resolve-google-api-key
gf doc pi-resolve-deepseek-api-key
gf doc pi-resolve-search-model-id
gf doc pi-web-search-config-model
```

## 函数分类索引

### 配置文件读取
- `pi-load-web-search-config` - 从配置目录读取 web-search.json 配置文件

### provider 解析
- `pi-resolve-web-search-provider` - 解析联网搜索使用的后端 provider

### 凭据与地址解析
- `pi-resolve-google-api-key` - 解析 Google 联网搜索使用的 API Key
- `pi-resolve-deepseek-api-key` - 解析 deepseek 联网搜索使用的 API Key
- `pi-resolve-search-model-id` - 解析联网搜索使用的模型标识
- `pi-web-search-config-model` - 从 web-search 配置中解析联网搜索使用的模型标识

## 设计说明

- `%default-search-model`：有效搜索 provider 专属缺省模型——DeepSeek 缺省
  `deepseek-flash`，Google 缺省 `gemini-2.5-flash`。
- `pi-resolve-search-model-id`：解析联网搜索使用的模型标识，provider 为有效搜索
  后端（deepseek/google）。优先级：显式模型 > web-search.json 模型 > 匹配会话
  provider 的 model-id > provider 缺省。会话 provider 与搜索 provider 不一致时
  跳过会话 model-id，避免跨 provider 串值；未传入 provider（两参数调用）时
  保留原有行为无条件使用会话 model-id。
- `%env-ref-str`：env 是 alist 时只查 env（测试可控），否则查真实环境变量。
- `%config-dir-from`：JSON 配置文件目录固定 `~/.gf/agent`（不再回退 `~/.pi/agent`）。
- `pi-load-web-search-config`：加载 `<config-dir>/web-search.json`（可用
  `PI_WEB_SEARCH_CONFIG` 指定路径）；格式 `{"provider": "deepseek|google",
  "model": "..."}`。存在时是全局覆盖：任何会话 provider/模型的 web_search 都
  用它；不存在或解析失败返回 `#f`。`opt-env` 提供时只查 opt-env（测试可控）。
- `pi-resolve-web-search-provider`：决定 web_search 用哪个后端，只有
  google/deepseek 两个后端，其余 provider 及缺省一律回退 deepseek，只有明确
  解析为 google 时继续使用 Gemini grounding。优先级：显式 opt >
  web-search.json（全局覆盖）> 环境变量 > config。
- `%deepseek-key-from-auth`：环境变量 + auth.json + deepseek 回退链
 （claude settings、`~/.deepseek.json` 等）。
- `pi-resolve-deepseek-api-key`：显式传入的 key 字符串但空白时直接失败不再回退
  （与 Google 版一致）；config 的 api-key 仅当 provider 是 deepseek 时才可用。
