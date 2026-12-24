# (gfcode guard index)：扩展包入口

`(gfcode guard index)` 是 Guard 扩展包的唯一入口，对应 `guard/gfcode/guard/index.scm`。它注册 `tool_call` 监听器，返回加载标记 `"guard-loaded"`，具体拦截逻辑委托给 `(gfcode guard tool-adapter)` 及下游内部子库。

## 为什么是包入口

扩展发现机制规定：某目录存在 `index.scm` 时，只把它作为扩展入口，同目录其余 `.scm` 视为内部子库。这与 `review`、`web-search` 的结构一致。

PR 2 曾把内部子库放进 `guard/gfcode/guard/` 却保留单文件入口 `guard/gfcode/guard.scm`，导致 6 个子库被当成独立扩展加载，报 `unbound variable extension`，`gf pi --help` 出现 WARN。包入口是修复该问题的必要条件。

## 扩展入口

- `extension` - 注册 Guard 的 `tool_call` 监听器，按 cwd 缓存策略快照，返回 `"guard-loaded"`。

## 测试

- `index/extension-test.scm` - 验证包扫描只暴露 index 一个入口、加载成功、精确 block、普通 echo 和非 bash 工具 continue，以及真实工具管线中 block 后执行器不运行。


## 补充说明（源码注释迁移）

- `add-dirs` 解析为相对 cwd 的绝对路径列表（非法项忽略）。
- 基础监听器按 `(cwd . add-dirs)` 缓存三层 policy 快照；叠加监听器按 `(cwd add-dirs . rule-ids)` 缓存，临时叠加层开启期间使用。
