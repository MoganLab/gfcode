# (liii pi code all-in-one request) 模块函数分类索引

`(liii pi code all-in-one request)` 是 Agent 主循环、压缩摘要与 all-in-one 调度器之间的请求门面：按伪模型 ID 找链，组装真实请求执行器与探活器，再调用链式调度；全链不可用时接入 recovery。链的节点列表为空时属于配置缺失，门面提前返回带 `/config` 提示的配置错误，不进入调度与 recovery。

```scheme
(import (liii pi code all-in-one request))
```

## 查看函数文档

```bash
gf doc pi-all-in-one-request-stream
```

## 函数分类索引

- `pi-all-in-one-request-stream` - 将元供应商请求转换为具体节点请求

## 请求门面的职责

门面只做六步，其余职责都在平铺模块里：

1. 加载用户配置，没读到就用默认配置（`all-in-one-load-or-default-config`）；
2. 解析伪模型 ID 对应的链；
3. 链的节点列表为空时立即返回带 `/config` 提示的配置错误，不探活、不真实请求、不进入 recovery；
4. 组装真实请求执行器（节点凭据、协议、模型元数据、思考等级收敛）与探活器；
5. 调用链式调度执行一整轮，真实请求失败即记录故障并顺延；
6. 全链枯竭时按 `continuous` 决定是否进入 recovery 等待与到期重试。

空链与全链枯竭是两种不同的失败：空链是配置缺失，等待与重试无法解决，因此不进入 recovery；
全链枯竭是节点暂时不可用，按 `continuous` 与 `max-wait-ms` 决定是否等待重试。

`active_node` 事件的时机与载荷（provider、model、thinkingLevel、contextWindow、
supports-thinking）保持不变；`supports-thinking` 取节点真实模型能力，不取伪模型的值。

## 导出边界

只公开 `pi-all-in-one-request-stream`。全链枯竭的错误文案构造器与空链的配置错误文案构造都属于内部实现，
其 `stopReason=error` 与错误说明文案由 `pi-all-in-one-request-stream-test.scm` 断言覆盖。


## 补充说明（源码注释迁移）

- 请求门面：Agent 主循环与压缩摘要共用的唯一公开入口。
- 节点键不变量：thinking-level 一律以节点默认值为准，supports-thinking 必须取节点真实模型能力，否则会被主 cfg 中伪模型的值覆盖，导致页脚判错等级后缀。
- headers 必须随节点交接：模型文件声明的自定义认证头（如 `x-goog-api-key`）由 `resolve-pi-config` 解析进节点配置，request 适配器要把它原样带回协议层，否则会被主 cfg 中伪模型的默认 Authorization 头覆盖，导致 Vertex MaaS 401。
- 节点配置解析失败收敛：模型已落盘但未启用时 `resolve-pi-config` 抛 `pi-config-error`（原始文本为 "Model ... is not available for provider ..."）。该异常发生在真实请求之前，调度器的 stop-reason=error 顺延逻辑捕获不到，会直接中断整条链。这里在解析边界只捕获 `pi-config-error`，记录一条带原始原因的节点级 [FAIL]，再返回 stop-reason=error 的结构化失败交回 `%run-chain-turn`，由它统一调用 `%record-and-skip` 记录故障、清粘性并继续后续节点。不记录凭据，不构造伪配置发起请求，也不放宽 `resolve-pi-config` 的白名单语义。
- `providers.json` 重复/格式错等全局配置错误抢 value-error/type-error，不在此捕获，维持原有冒泡行为，避免被误当成节点故障顺延并掩盖真正问题。
- 未启用等配置解析失败已交回 stop-reason=error 的结构化失败，不变发 active_node、不进入真实请求桩，由 `%run-chain-turn` 按链式规则顺延。交接前把实际节点告知前台，供页脚展示（active_node 载荷不变）。
- 一轮链式尝试：真实请求失败即记录故障并顺延到下一节点，仍有未试候选就继续；真实请求预算用尽（含单节点链与末节点失败）时统一按全链结算，返回 exhausted 哨兵交给门面进入 recovery，而不是把该节点的错误响应当作整轮结果。
- 请求门面五步：加载或回退配置 -> 解析伪模型对应的链 -> 组装执行器与探活器 -> 执行一整轮调度 -> 全链枯竭时接入 recovery。
