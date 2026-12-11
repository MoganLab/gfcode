# (liii pi code config model-catalog-sync)

`pi-sync-model-catalog!` 从当前 OAuth 站点读取 gfcode-go-cn 模型目录，整批校验后写入当前配置目录。生产传输使用 curl，测试可注入传输、凭据和写入器。
