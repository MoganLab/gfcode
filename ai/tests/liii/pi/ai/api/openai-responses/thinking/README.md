# Responses 思考参数

- `responses-resolve-model-entry-test.scm`：按网关与完整模型 ID 查找条目。
- `responses-thinking-request-params-test.scm`：只对显式映射编码 `reasoning.effort`。

从仓库根目录运行 `gf test ai/tests/liii/pi/ai/api/openai-responses/thinking/`。

## 设计说明

- `responses-thinking-request-params` 生成 `reasoning` 字段（含 `effort` 与 `summary`：`off` 时 `summary` 为 `"none"`，其余为 `"auto"`），条件为：模型支持 reasoning、`target` 非空、`thinkingFormat` 为 `"openai"`（缺省即 `"openai"`）且 `compat.supportsReasoningEffort` 不为 JSON `false`（缺省视为支持）。
- `target == "off"` 但模型没有声明 `thinkingLevelMap` 时不发送 `reasoning` 参数：没有显式关闭编码时使用服务端默认值，不发送非法的 `effort="off"`。
