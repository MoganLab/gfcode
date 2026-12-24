# (gfcode guard policy)：规则匹配与最终决策

本模块把 walker 产生的 invocation 与 policy 中的 `sh-guard-rule` 比较，生成 `sh-guard-violation` 命中记录，再汇总成一个 `sh-guard-decision`。核心数据结构的完整定义见 `../types/README.md`。

## 1\. sh-guard-canonical-command

```scheme
(sh-guard-canonical-command name) ; => string?
```

规范化命令名：

- 去掉 `/` 或 `\\` 分隔的目录前缀；
- 转为小写；
- 去掉 Windows 的 `.exe`、`.cmd`、`.bat`、`.com` 后缀。

因此 `/usr/bin/git`、`C:\\tools\\GIT.EXE` 和 `git` 可按同一规则匹配。该函数只做命令名规范化，不查找可执行文件。

## 2\. sh-guard-match-invocations

```scheme
(sh-guard-match-invocations invocations policy [cwd]) ; => sh-guard-violation 列表
```

对每个 invocation 检查全部规则，返回所有命中项，不在首个 block 后停止。这样最终决策可以保留完整诊断。

匹配条件：

- 规则的 `tool` 与 invocation 的 `tool` 相等（规则缺省为 `bash`，invocation 未标注时按 `bash` 处理）；
- 规范化后的 `command` 相等；规则 `command` 缺省或取 `"*"` 时匹配任意命令；
- 配置 `args` 时，实际参数必须全部静态且逐项完整相等；
- 配置 `subcommand` 时，首个非选项参数必须相等；
- `required-options` 全部出现；
- `forbidden-options` 均未出现；
- 含动态参数时，仅 `dynamicArgs = "block"` 的规则可参与匹配；
- 配置 `pathPrefix` 时，invocation 的 `write-target` 相对 `cwd` 规范化为绝对路径并解析符号链接（物理落点），必须落在该前缀内（按路径分量逐段比较，Windows 下不区分大小写）；`pathPrefixNegate` 为真时取反。invocation 没有 `write-target`（`#f`，无写操作）时不命中；`write-target` 为 `unknown-write-target`（无法静态确定）时 fail-closed：block 规则命中、allow 规则不命中。bash 重定向写目标的提取见 `../walker/README.md`。
- 前缀 `pathPrefix` 能解析成物理路径时用物理路径，否则退回词法路径。
- 写目标无法确定物理落点时 fail-closed：解析结果里仍残留符号链接（悬空链接，或 Windows 下 `path-resolve` 不解析的符号链接）即视为不可判定，此时带 `pathPrefix` 的 block 规则一律命中、allow 规则一律不命中，避免经链接绕回工作区的写入被当成工作区外放行。

规则侧 `pathPrefix` 支持特殊 token `@tmpdir`：前缀以整段 `@tmpdir` 开头（`@tmpdir`、`@tmpdir/sub`）时展开为当前平台临时目录，取值顺序 `TMPDIR` \> `TEMP` \> `TMP`，都缺省时回退 `/tmp`；`@tmpdirfoo` 不算 token。token 只在规则侧展开，invocation 的 `write-target` 保持原样（工具自身不认 `@tmpdir`）。展开后再走同一套规范化与逐段前缀比较，因此 `@tmpdir/../x` 这类逃逸路径不会命中。

选项检查支持 `--option=value` 和合并短选项，并在 `--` 后停止选项识别。这里的匹配是 PR 2 的最小命令规则语言，不是任意 shell 表达式求值器。

## 3\. sh-guard-decide-invocations

```scheme
(sh-guard-decide-invocations invocations policy [cwd]) ; => sh-guard-decision?
```

`cwd` 用于解析 `pathPrefix` 与 `write-target`，缺省为 `"."`。

汇总规则：

1. `policy.config-error` 非 `#f` 时直接 block，规则 ID 为 `config.error`；
2. 无命中记录时 allow；
3. 否则选最高 priority；
4. 同级中 block 覆盖 allow；
5. decision 的 violations 保留所有命中项，包括低优先级项。

普通 allow 只能影响普通规则命中的汇总，不能覆盖配置、解析、输入或分析错误。


## 补充说明（源码注释迁移）

- invocation 未标注 tool 时按 bash 处理，兼容 walker 之外的旧调用方。
- 集群短选项：actual 为 `-abc` 形、option 为 `-x` 形（单字符短选项）时，把 option 去掉首 `-` 的字母当作集群成员查找。长度 >= 2 覆盖 `-r`/`-R` 这类单字符短选项，使其在 `-rn`/`-nr`/`-rni` 等集群中也能命中；长选项（`--hard`）被 `not (string-prefix? "--" option)` 挡在集群外，不受影响。
- `command` 缺省或取 `'*'` 表示"任意命令"。
- 物理解析要调 `path-stat`，缺失路径会抛 `file-not-found-error`。Goldfish Scheme 在 `filter`/`any`/`every` 的谓词里捕获异常会静默终止进程（无报错、退出码 0），而规则匹配恰恰跑在 filter 谓词里：写目标还不存在（write 新建文件的常态）就会让整个进程消失。因此前缀与写目标必须在进入 filter 之前解析好：每条规则、每条 invocation 各解析一次，谓词内只做纯路径比较。
- `prepare-rule` 返回 `(rule prefix . extra-prefixes)`：negate 规则携带额外工作区前缀列表，这些目录同样算"工作区内"。解析在 filter 之外完成。
- `write-target` 语义：`#f` 表示无写操作（普通命令、`/dev/null`、`2>&1`），路径字符串表示已确定的写目标，`'unknown-write-target` 表示无法静态确定。无写操作 -> `%no-target`（路径规则不命中）；无法确定 -> `#f`（fail-closed：block 命中、allow 不命中，与符号链接落点不可解析一致）。Windows 下 POSIX/MSYS 写目标（`/tmp`、`/c/...`）先规范化为真实绝对路径，仅供权限匹配，不改写原始 invocation。
- 目录项变更（如 mv 源、`touch -h` 链接本身）：按词法路径裁决，不跟随最终符号链接，不做 link-free 物理校验。父目录仍物理解析，最终分量只词法保留。
- 预处理本身同样用显式循环，不走高阶函数。
- prefix / target 已在 filter 之外解析好。无写目标不命中；无法物理解析时 fail-closed（block 命中、allow 不命中）。negate 规则：目标在主前缀或任一 extra 前缀内都算"工作区内"，都不在才命中。
- 按 invocation 分组返回命中记录。`decide` 必须拿到分组结果：优先级只在单条 invocation 内部比较，跨 invocation 混算会让命令链里无害命令的高优先级 allow 掩盖另一条命令的 block（如 `grep -r x . | grep y`）。
- 扁平化视图，保持既有导出语义：返回全部规则命中记录。单条 invocation 内部最高优先级生效，同优先级 block 覆盖 allow；跨 invocation 任一条被 block 即整体 block，显式循环而非 `any`，避免谓词内异常导致进程静默退出。
