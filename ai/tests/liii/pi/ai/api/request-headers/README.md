# (liii pi ai api request-headers)

[`pi-apply-provider-headers`](pi-apply-provider-headers-test.scm) 在每次推理发送前接收供应商、原始模型 ID 与组装好的请求头。它不依赖具体协议、URL 或配置结构。仅 gfcode-go-cn 需要唯一的百分号编码 `model` 头。

## 说明

- 导出函数 `pi-apply-provider-headers` 每次推理尝试都从请求体的原始 `model-id` 生成 `"model"` 请求头（经 `uri-encode`，并去掉已有的大小写不同的旧 `model` 头），不从已有头值推导；`model-id` 非非空字符串时抛 `'model-id-error`。仅对 `gfcode-go-cn` 生效，其它 provider 原样返回 `headers`。
