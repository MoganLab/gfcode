# (liii pi code config model-catalog-sync)

`gf test code/tests/liii/pi/code/config/model-catalog-sync/` 验证锁外请求、锁内快照复核和完整空批次。`%sync-provider!` 统一分派各供应商。HTTP 和文件替换测试参数从本模块导入。

`pi-sync-model-catalog!` 从当前 OAuth 站点读取 gfcode-go-cn 模型目录，整批校验后写入当前配置目录。生产传输使用 curl，测试可注入传输、凭据和写入器。


## 补充说明（源码注释迁移）

- 在 `dynamic-wind` 内 catch，使 cleanup 不能替换待处理的错误。
