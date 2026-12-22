# (gfcode guard index)：插件入口与模块索引

`(gfcode guard index)` 是 Guard 唯一的扩展入口，文件为 `guard/gfcode/guard/index.scm`。扩展发现机制规定：某目录存在 `index.scm` 时只把它作为入口，同目录其余 `.scm` 为内部子库，不会被单独加载。这与 `review`、`web-search` 的包结构一致。

> 历史教训：曾一度把内部子库放进 `guard/gfcode/guard/` 却保留单文件入口 `guard/gfcode/guard.scm`，导致 6 个子库被当成独立扩展加载、报 `unbound variable extension`（`gf pi --help` 出现 WARN）。包入口是修复该问题的必要条件。

本分支在七模块拆分基础上裁剪为精简版：内置默认 policy 仅启用一个 `default` 集合，该集合通过 rule-id 字符串引用内置规则库 `resources/rules/<id>.json`：拦截工作区外的 `edit` / `write`，并用 `@tmpdir` token 放行系统临时目录。rule-id 引用机制已落地（去 `resources/rules/<id>.json` 读文件加载）。

规则库里另有两条**默认不启用**的只读规则 `block.edit.inside-workspace` / `block.write.inside-workspace`（工作区内禁止 `edit` / `write`），供宿主通过 `(gfcode guard overlay)` 临时叠加（code-review 审查会话即用此机制）。

## 扩展入口

```scheme
(import (gfcode guard index))
(extension api)       ; => "guard-loaded"
(extension api ctx)   ; => "guard-loaded"
```

`extension` 不返回 decision；后续工具调用由监听器返回 continue 或 block。监听器使用扩展上下文的 cwd 加载项目策略；没有上下文时使用 `"."`。

## 内部模块

| 模块                           | 职责                                           | 文档                                               |
| ------------------------------ | ---------------------------------------------- | -------------------------------------------------- |
| `(gfcode guard types)`         | policy、rule、violation、decision 核心数据模型 | [types/README.md](types/README.md)                 |
| `(gfcode guard config)`        | 三层 JSON 读取、校验、按 ID 合并及配置错误状态 | [config/README.md](config/README.md)               |
| `(gfcode guard overlay)`       | 临时叠加内置规则 rule-id，作用域结束后恢复     | [overlay/README.md](overlay/README.md)             |
| `(gfcode guard walker)`        | 无副作用的 sh-stem 全树遍历和动态性标记        | [walker/README.md](walker/README.md)               |
| `(gfcode guard policy)`        | 命令匹配、命中记录和 allow/block 汇总          | [policy/README.md](policy/README.md)               |
| `(gfcode guard ast)`           | 将 walker 和 policy 组合为宿主无关 API         | [ast/README.md](ast/README.md)                     |
| `(gfcode guard tool-adapter)`  | bash payload、解析错误和扩展事件适配           | [tool-adapter/README.md](tool-adapter/README.md)   |
| `(gfcode guard command sed)`   | sed 参数解析与就地修改写权限                   | [command/sed/README.md](command/sed/README.md)     |
| `(gfcode guard command cp)`    | cp 参数解析与复制目的地写权限                  | [command/cp/README.md](command/cp/README.md)       |
| `(gfcode guard command mv)`    | mv 参数解析与源/目的地写权限                   | [command/mv/README.md](command/mv/README.md)       |
| `(gfcode guard command rm)`    | rm 参数解析与删除目标写权限                    | [command/rm/README.md](command/rm/README.md)       |
| `(gfcode guard command git)`   | git 参数解析与工作树/元数据写权限              | [command/git/README.md](command/git/README.md)     |
| `(gfcode guard command find)`  | find 参数解析与搜索/内嵌命令写权限             | [command/find/README.md](command/find/README.md)   |
| `(gfcode guard command touch)` | touch 参数解析与时间戳/创建写权限              | [command/touch/README.md](command/touch/README.md) |

这些内部子库只由插件入口或其依赖导入，不作为额外扩展入口。包入口的加载与拦截集成测试见 [index/README.md](index/README.md)。

## 默认行为

内置默认 policy 启用 `default` 集合，经 rule-id 引用以下规则：

开启临时叠加层时（如审查会话），叠加规则在三层合并结果之上生效，窗口结束后恢复。审查窗口内工作区写入被禁止，但 `@tmpdir` 下的临时副本仍由高优先级 allow 规则放行。

- `block.edit.outside-workspace` / `block.write.outside-workspace`（priority 20）：拦截工作区（cwd）之外的 `edit` / `write`；
- `block.bash.outside-workspace`（priority 20）：拦截通过 Bash 重定向（`>` / `>>` / `2>`）以及已接入命令自身写目标（`sed -i` 就地修改、`cp` 复制目的地、`mv` 源路径与目的地、`rm` 删除目标、`git switch` / `git checkout` 工作树与元数据目录、`find` 删除起点/输出文件及 `-exec` 系列内嵌命令写目标）向工作区之外的文件写入；
- `allow.edit.tmpdir` / `allow.write.tmpdir`（priority 30）：放行系统临时目录内的 `edit` / `write`。`pathPrefix` 取特殊 token `@tmpdir`，展开顺序 `TMPDIR` \> `TEMP` \> `TMP` \> `/tmp`；token 只在规则侧展开，工具入参路径不变。
- `allow.bash.tmpdir`（priority 30）：放行系统临时目录内的 Bash 重定向写入与已接入命令的写目标。

## 命令自身写目标

除 Shell 重定向外，walker 对已接入命令解析其自身的文件写入语义，提取写目标后与重定向写目标统一参与路径规则裁决：

- `sed`：就地修改（`-i` / `--in-place`）的原文件与备份文件；普通读取无写目标。详见 [command/sed/README.md](command/sed/README.md)。
- `cp`：复制目的地（末参数或 `-t` / `--target-directory`）；源文件读取不受限。详见 [command/cp/README.md](command/cp/README.md)。
- `mv`：源路径与目的地都属于写操作（`mv` 会移除原路径）；源与目的地各成独立写目标，任一路径越界即整体 block。详见 [command/mv/README.md](command/mv/README.md)。
- `rm`：删除目标（操作数）属于写操作（目录项变更，不跟随最终符号链接）；每个操作数各成独立写目标，任一越界即整体 block。详见 [command/rm/README.md](command/rm/README.md)。
- `git`：`switch` / `checkout` 视为潜在工作树写入，按命令语义判断不关心实际文件变化；定位工作树根目录与 Git 元数据目录（`.git`）各成独立写目标，任一越界即整体 block。只读子命令（`status` / `log` / `diff` 等）无写目标。详见 [command/git/README.md](command/git/README.md)。
- `find`：`-delete` 以搜索起点代表潜在删除范围（`-H`/`-L` 链接模式标为未知），`-fprint`/`-fprint0`/`-fprintf`/`-fls` 以输出文件为写目标；`-exec`/`-execdir`/`-ok`/`-okdir` 的内嵌命令展开为独立 invocation 复用各命令的写权限提取。只读搜索无写目标；`sh -c` 等二次 Shell、动态命令名和未闭合执行动作直接分析失败拦截。详见 [command/find/README.md](command/find/README.md)。
- `touch`：每个文件操作数产生写权限（时间戳修改或创建空文件）；默认形式跟随最终符号链接（`entry?=#f`），`-h`/`--no-dereference` 按目录项词法路径裁决不跟随（`entry?=#t`）；`-d`/`-r`/`-t` 取值被跳过，`-r` 参考文件不产生写权限。详见 [command/touch/README.md](command/touch/README.md)。

命令写目标与重定向写目标各成独立 invocation，任一越界即整体 block；无法静态确定的写目标标记为 `unknown-write-target`，fail-closed。未接入命令仍按原行为（仅重定向写目标）。

其他未命中调用 allow。配置错误、bash 输入错误、shell 解析失败和 AST 分析失败也 block。`read` 工具不在 Guard 管辖范围内。

Guard 不实现审批 UI、yolo 或完整操作系统沙箱。
