# (liii pi code config catalog credentials)

从仓库根目录运行 `gf test code/tests/liii/pi/code/config/catalog/credentials/`。

- `kind-of` 返回凭据类型。
- `access-of` 返回按需读取凭据的过程。
- `capture-of` 返回用于绑定请求快照的过程，登录变化后快照失效。
- `refresh-of` 返回 OAuth 续期过程，API Key 上下文返回 `#f`。


## 补充说明（源码注释迁移）

- 只有选中 provider 的已保存登录才合格，无推理回退。任务携带所提交登录的摘要，绝不携带登录本身。
