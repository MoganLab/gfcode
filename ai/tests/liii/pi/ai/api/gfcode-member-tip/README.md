# (liii pi ai api gfcode-member-tip)

[`pi-gfcode-member-error-message`](pi-gfcode-member-error-message-test.scm) 为 `gfcode-go-cn` 的 401 和 403 响应选择会员提示。明确的 `4051` 优先使用直返文案，补取失败时使用默认短文案。网关拒绝样例补取失败时返回 `#f`，由调用方继续原错误处理。
