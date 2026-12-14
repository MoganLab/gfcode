# (liii pi ai api request-headers)

[`pi-apply-provider-headers`](pi-apply-provider-headers-test.scm) 在每次推理发送前接收供应商、原始模型 ID 与组装好的请求头。它不依赖具体协议、URL 或配置结构。仅 gfcode-go-cn 需要唯一的百分号编码 `model` 头。
