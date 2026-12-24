# (gfcode guard path-match)：路径前缀匹配

`(gfcode guard path-match)` 把 guard 规则的 `pathPrefix` 与写目标统一解析为绝对、规范、可比较的形式，再做按路径分量的前缀判定，避免 `"/ws"` 误命中 `"/ws-other"`。它还承担 `@tmpdir` / `@workspace` 记号展开与符号链接物理落点判定。

## 1. 记号展开与规范化

```scheme
(expand-tmpdir raw)            ; @tmpdir 独占段展开为平台临时目录，其余原样
(resolve-against raw base)     ; 相对 cwd 规范化为绝对路径（先展开 ~）
```

- `@tmpdir` 取值顺序 `TMPDIR > TEMP > TMP`，都缺省回退 `/tmp`；只展开规则侧，写目标保持原样。
- `@workspace` 在 `prefix-path` 中等价于 `.`（主 cwd）。

## 2. 前缀与物理判定

```scheme
(parts-prefix? prefix-parts target-parts) ; 路径分量逐段比较（Windows 大小写不敏感）
(physical-path raw cwd)                   ; 无符号链接返回物理路径，否则 #f
(prefix-path raw cwd)                      ; 物理优先，否则退回词法 resolve（始终返回 path）
```

`physical-path` 逐级向上检查整条链路：任何一级是符号链接（含悬空）即返回 `#f`，写目标真实落点不可判定，调用方需 fail-closed。`prefix-path` 用于可信锚点，物理优先但始终返回 path。

## 3. 与判定的关系

`(gfcode guard policy)` 在 `prepare-rule` / `prepare-invocation` 阶段调用本库完成解析，filter 谓词内只做纯路径比较，避免谓词内捕获异常导致进程静默退出。前缀与写目标各解析一次。


## 补充说明（源码注释迁移）

- `@tmpdir` 特殊前缀：规则 `pathPrefix` 以整段 token `@tmpdir` 开头时展开为当前平台临时目录。展开后必须是真实绝对路径，不保留占位符。与 `sh-tmp-dir` 共用同一取值顺序，保证规则侧与写目标侧判定一致。只展开规则侧路径：invocation 的写目标保持原样，避免与工具自身的路径解析语义分叉。
- token 必须独占路径段：`@tmpdir`、`@tmpdir/x` 命中，`@tmpdirfoo` 不命中。返回 token 长度或 `#f`（不能直接用 `and`/`or`，其结果会是布尔值）。
- 路径前缀匹配：两侧都先相对 cwd 规范化为绝对路径，再按路径分量逐段比较，避免 `/ws` 误命中 `/ws-other`。Windows 下比较不区分大小写。
- 目录项变更（如 mv 源、`touch -h` 链接本身）：解析父目录但保留最终项名，不跟随最终符号链接。与 `resolve-against` 共用相对/绝对/含 `~` 的规范化，但对最终分量只做词法保留，使指向工作区外的链接按目录项词法路径裁决。父目录仍走 `path-resolve`：父级中的链接物理解析后才能稳定判断前缀归属。
- `path-resolve` 只把"已存在且可解析"的前缀解析成物理路径：悬空符号链接（以及 Windows 下所有符号链接）会原样留在结果里。这时写目标的真实落点不可判定，必须与"确定落在前缀内/外"区分开，否则经链接绕回工作区的写入会被当成工作区外放行。
- 逐级向上检查整条链路：任何一级是符号链接即说明落点尚未解析；`path-stat` 取 lstat 语义，悬空链接同样能识别为符号链接。
- 前缀是可信锚点：能物理解析就用物理路径，否则退回词法路径。`@workspace` 记号 ≡ 主工作区根（cwd），与 `.` 等价但更显式。
- Windows 权限路径别名规范化：把 POSIX/MSYS 风格路径解析为真实绝对路径，供 Guard 权限匹配使用。仅在权限层生效，不改写原始 AST 或执行 argv。复用 gfsh 的 `sh-map-windows-path`，保证规则侧、权限侧与文件工具一致。非 Windows 原样返回。
