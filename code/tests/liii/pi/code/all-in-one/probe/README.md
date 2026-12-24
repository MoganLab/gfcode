# (liii pi code all-in-one probe) 模块函数分类索引

`(liii pi code all-in-one probe)` 在进程内通过 `pi-request-provider` 非流式入口向候选节点发送单次轻量探测请求（`ping`）。预检不恢复或写入主会话，不加载工具与技能；避免子进程开销并直接获取结构化响应状态，失败统一追加到配置目录下的按天日志 `logs/pi-YYYY-MM-DD.log`。

探活遵循 gf pi 既有重试机制，但与长任务重试预算解耦：最多重试 3 次，退避基数取用户配置（上限 2000ms），单次退避上限 10s，用户显式禁用重试时探活也不重试。429 限流节点因此能快速失败并及时切换备用节点。

探活请求的 `max-tokens` 固定压到 16，避免思考型模型吃满预算导致探活超时。

使用时导入：

```scheme
(import (liii pi code all-in-one probe))
```

## 查看函数文档

```bash
gf doc pi-probe-node
gf doc pi-probe-error-code
gf doc pi-probe-prompt
gf doc pi-probe-max-tokens-metadata
gf doc pi-probe-retry-config
```

## 函数分类索引

### 探活入口

- `pi-probe-node` - 进程内轻量预检节点，支持非流式请求、超时控制、隔离配置与失败日志记录

### 探活常量与配置

- `pi-probe-prompt` - 微型预检提示词常量 `ping`
- `pi-probe-max-tokens-metadata` - 把节点模型元数据的 max-tokens 覆盖为探活专用的 16
- `pi-probe-retry-config` - 计算探活专用的重试预算配置（最多 3 次重试，退避有界）

### 错误分类

- `pi-probe-error-code` - 从预检失败文本或异常信息提取 HTTP 状态码、timeout 或 error

## 导出边界

失败分类与日志拼接（`%probe-response-failure`、`%assistant-probe-failure`、
`%network-error-code`、`%failure`）都是实现细节，不导出；它们的行为由
`pi-probe-node-test.scm` 的日志断言与 `pi-probe-error-code-test.scm` 的错误码断言覆盖。


## 补充说明（源码注释迁移）

- 探活不消耗思考预算：只保留极小输出上限，让响应只返回结构化状态（stop/length 也算链路健康）。
- 重试预算不变量：最多 3 次、退避基数取用户配置（封顶 2000ms）、单次退避上限 10s，用户显式禁用重试时探活也不重试。探活因此不会被 provider 级大额重试预算拖成长达数分钟的等待。
- 节点配置解析：与真实请求路径一致走 `resolve-pi-config`，不再用全类型 catch 构造空 baseUrl 的兜底配置。模型未启用等 `pi-config-error` 会冒泡到 `pi-probe-node` 的外层 catch，由 `%request-exception-failure` 以 config-error 分类记 [FAIL] 并保留原始 "Model ... is not available for provider ..." 原因后返回 `#f`，避免把配置错误伪装成网络失败或空地址请求。
- 探活只验证链路可用：非 error/aborted 的结构化 assistant 即健康，即使 max_tokens 截断导致正文为空（stop=length）。
- 配置解析失败（如未启用模型）单独归类为 config-error，保留原始文本；其余异常沿用既有 error=>exception 收敛，使现有探活日志格式不变。
- 失败统一写 FAIL 日志后返回 `#f`，成功不写日志；调用方只看布尔值。`opt-retry` 缺省为 `#f`：沿用 gf pi 既有重试机制，429 耗尽才判不可用。
