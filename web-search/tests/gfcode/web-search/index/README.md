# (gfcode web-search index) extension 单元测试

验证 `web-search/gfcode/web-search/index.scm` 导出的 `extension` 工厂。

从仓库根目录运行：

```bash
gf test web-search/tests/gfcode/web-search
```

- `extension-test.scm` - 扩展加载与行为验证

## 设计说明

web-search 扩展注册 `web_search` 工具并声明默认启用（`:default-active? #t`，
由 `resolve-active-tools` 并入默认集）；实现位于 `(gfcode web-search ...)` 子库。
