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
