# (liii pi code core extensions loader) 模块函数分类索引

`(liii pi code core extensions loader)` 提供扩展脚本的加载与加载结果汇总能力。

使用时导入：

```scheme
(import (liii pi code core extensions loader))
```

## 查看函数文档

```bash
gf doc pi-load-extension
gf doc pi-load-extensions
gf doc pi-load-results-success-count
gf doc pi-load-results-failed-count
```

## 函数分类索引

### 扩展加载
- `pi-load-extension` - 加载单个扩展脚本并返回加载结果
- `pi-load-extensions` - 批量加载扩展脚本并汇总加载结果
- `pi-load-results-success-count` - 读取扩展加载报告中的成功数量
- `pi-load-results-failed-count` - 读取扩展加载报告中的失败数量


## 补充说明（源码注释迁移）

- `index.scm` 位于扩展子目录内：库名为 `(gfcode <dir> index)`，root 取 `gfcode` 目录本身；单文件入口仍为 `(gfcode <stem>)`。
- 变参工厂（如 `(api . opt-context)`）的 arity 最小值是 1，须按"能否接受 2 个参数"判定，否则 ctx 传不进去。
- 容错：把扩展根目录加入全局 `*load-path*`。go worker（独立 s7 会话）的前导 import 会重放主会话全部已加载库，但只恢复 `*load-path*`。扩展库经 `%call-with-library-root` 临时挂载根目录加载，加载完成后根目录即被移除；若扩展位于 load-path 之外（典型如用户级 `~/.gf/gfcode` 的插件，尤其 Windows junction：`path-resolve` 在 Windows 不解析链接，root 停留在链接路径上），worker 前导 import 将找不到该扩展文件而抛 io-io，导致 worker 启动即死、TUI 全部任务无响应。故加载成功后把根目录常驻 `*load-path*`，保证任何会话（含 go worker）都能重新 import 扩展库；加载失败则不注册，坏扩展只降级为 [WARN]，不会毒化 worker。
- s7 的 catch 拿到的 args 通常是 `(list 格式串 参数...)`；但经 define-library 边界抛出的 `(error 'sym "msg")` 会退化成循环引用结构，`object->string` 只能看到 `#1=((#1#))`。这里尽力把格式串与参数展开成可读文本（`~A`/`~S`/`~D` 简单替换，循环结构直接 `object->string`），展开失败则退回 `object->string`，绝不因格式化而抛错。
- 错误日志：加载失败除了向 stderr 打 [WARN] 外，还以 ERROR 级别写入 `~/.gf/agent/logs/pi-YYYY-MM-DD.log`（与 HTTP 异常共用同一份日志），方便插件开发者与使用者在 TUI 冲掉 stderr 后仍能事后定位问题。`PI_LOG=off` 可关闭；写日志本身失败静默忽略，不影响加载结果。
