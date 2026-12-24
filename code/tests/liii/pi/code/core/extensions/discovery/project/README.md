# (liii pi code core extensions discovery project) 模块函数索引

定位项目根与 domain 根，导出均以 `%` 前缀属 extensions 域内部使用。

- `%find-project-root` - 从 dir 逐级向上查找含 `gfproject.json` 的目录
- `%project-domain-roots` - 读取 gfproject.json 的 domains 声明
- `%domain-lib-root?` - domain 内部库子树判定

## 设计说明

- 定位项目根：`gf test` 以 domain 根为 cwd（如 `<repo>/code`），项目根在其父目录，故不能只看 cwd 自身。
- 读取 `gfproject.json` 的 domains 声明返回 `((name . root-dir) ...)`；文件缺失、解析失败或无 domains 时返回 `'()`。先词法绝对化：`path-join` 会折叠 `"."` 段（如 `(path-join "." "x") => "x"`），相对 marker 在 domain 根 cwd 下会误指 cwd 自身而非父目录。
- load-path 根对应项目的 domains 声明：`gfproject.json` 可能在根本目录（root 即项目根）或其父目录（root 是 domain 根，如 `<repo>/app`）。
- domain 内部库子树判定：`gfcode/<域名>/` 存在且不是带 `index.scm` 的扩展包时，该 `gfcode/` 是 domain 内部库子树（如 `app/gfcode/app/`）而非扩展目录。带 `index.scm` 的包（`web-search/gfcode/web-search/`、`guard/gfcode/guard/`）是扩展包，即使与 domain 同名也仍须扫描。`normalize` 为词法路径归一化函数，由调用方提供。
- 父目录层的 domain 声明匹配：root 本身是声明的 domain 根（如 `<repo>/app`）且 `gfcode/<域名>/` 是库子树时同样跳过。先绝对化 root 再取 parent：相对路径的 `path-parent` 会停在 `"."`，导致 `"../app"` 的父目录误判为仓库根自身。
- 词法归一化后比较（折叠 `..` 段）：load-path 常含 `"../app"` 这类相对路径，`path-absolute` 不折叠 `..`，直接 `path=?` 会漏判。
- 内置层扫描目录：`PI_BUILTIN_EXTENSIONS_DIR` 显式指定时只用该目录保证隔离；相对路径按项目根解析（`gf test` 以 domain 根为 cwd，不能按进程 cwd 解析）。未指定时 = 默认内置目录 + 源码树各 domain 的 `gfcode/` 目录 + 项目级 `.gf/gfcode`。按归一化路径去重保持原有顺序。
