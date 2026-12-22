# (gfcode guard walker)：sh-stem 纯遍历器

本模块把 sh-stem AST 转成策略引擎使用的命令调用列表。它只检查 AST 结构：不执行命令替换、不读取环境变量、不切换目录、不创建子进程、不写文件。

## 1\. sh-guard-walk

```scheme
(sh-guard-walk ast (cwd ".")) ; => invocation 列表
```

`ast` 通常来自 `(liii gfsh parser)` 的 `bash->sh-stem`。可选 `cwd` 用于解析相对写目标与跟踪 `cd`，缺省 `"."`。每个 invocation 是关联列表：

| 键                 | 类型                             | 含义                                                                                                                                                                                    |
| ------------------ | -------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `tool`             | 字符串                           | 固定为 `"bash"`；供规则的 `tool` 维度匹配。                                                                                                                                             |
| `command`          | 字符串                           | 静态命令名，尚未做路径/大小写规范化。                                                                                                                                                   |
| `args`             | 列表                             | 参数顺序；静态参数为字符串，动态参数位置为 `#f`。                                                                                                                                       |
| `dynamic-command?` | 布尔值                           | 成功返回时固定为 `#f`；动态命令名会直接分析失败。                                                                                                                                       |
| `dynamic-args?`    | 布尔值                           | 任一参数是否含变量、波浪号、命令替换或动态拼接。                                                                                                                                        |
| `write-target`     | 路径/`#f`/`unknown-write-target` | 写目标：`#f` 表示无写操作（普通命令、`/dev/null`、`2>&1`），绝对路径字符串表示确定的写目标，`'unknown-write-target` 表示无法静态确定。多重重定向的每个写目标独立展开为一条 invocation。 |

示例：

```scheme
(sh-guard-walk (bash->sh-stem "git status"))
;; => (((tool . "bash")
;;      (command . "git")
;;      (args "status")
;;      (dynamic-command? . #f)
;;      (dynamic-args? . #f)
;;      (write-target . #f)))

(sh-guard-walk (bash->sh-stem "echo $VALUE"))
;; args 为 (#f)，dynamic-args? 为 #t

(sh-guard-walk (bash->sh-stem "echo hi > out.txt") "/ws")
;; write-target 为 "/ws/out.txt"

(sh-guard-walk (bash->sh-stem "echo hi > $OUT"))
;; write-target 为 'unknown-write-target
```

## 2\. AST 覆盖

| 节点                                     | 行为                                                                                                                                                                                                                                                                                                                                    |
| ---------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 普通命令                                 | 产生一个 invocation。                                                                                                                                                                                                                                                                                                                   |
| `sh-and`、`sh-or`、`sh-seq`、`sh-pipe`   | 遍历全部分支，不根据短路语义跳过命令。                                                                                                                                                                                                                                                                                                  |
| `sh-if`                                  | 检查条件、then、else 三部分。                                                                                                                                                                                                                                                                                                           |
| `sh-while`                               | 检查循环条件及循环体中的命令（不支持执行，仅静态分析）。                                                                                                                                                                                                                                                                                |
| `sh-case`                                | 检查待匹配词、各分支模式中的动态词及分支体命令（不支持执行，仅静态分析）。                                                                                                                                                                                                                                                              |
| `sh-not`、`sh-bg`                        | 检查内部命令。                                                                                                                                                                                                                                                                                                                          |
| `gfsh`、`sh-group`                       | 检查子 shell/分组中的全部命令。                                                                                                                                                                                                                                                                                                         |
| `sh-for`                                 | 检查循环列表中的动态词及循环体。                                                                                                                                                                                                                                                                                                        |
| `sh-set`                                 | 检查值中的动态词/命令替换；静态可定的赋值记入分析上下文供后续重定向路径展开，不修改真实环境。                                                                                                                                                                                                                                           |
| `sh-out`、`sh-append`、`sh-err`、`sh-in` | 提取写目标（`sh-out`/`sh-append`/`sh-err` 到文件路径，`sh-in`、`2>&1`、`/dev/null` 不产生写目标），按当前 cwd 解析为绝对路径；同时检查目标中的动态词及被包裹命令。                                                                                                                                                                      |
| `sh-cmd`                                 | 递归分析替换内命令，但不执行替换。                                                                                                                                                                                                                                                                                                      |
| `sh-ref`、`sh-tilde`、`sh-concat`        | 标记动态性；重定向目标位上尽可能静态展开（`sh-ref` 先查分析上下文变量再回退 `getenv`，`sh-tilde` 按平台 home 展开，`sh-concat` 各部分均可定才拼接）。                                                                                                                                                                                   |
| `sh-heredoc`                             | 作为数据处理，不把正文当成命令。                                                                                                                                                                                                                                                                                                        |
| `noop`                                   | 返回空调用列表。                                                                                                                                                                                                                                                                                                                        |
| `env`                                    | 跳过赋值和已支持的包装选项，分析实际内部命令。                                                                                                                                                                                                                                                                                          |
| `find`                                   | 只读形式保留一条无写目标 invocation；`-delete` 以搜索起点作为写目标，文件输出选项以输出文件作为写目标；`-exec`/`-execdir`/`-ok`/`-okdir` 的内嵌命令展开为额外 invocation，复用对应命令的写权限解析。`-execdir` 内嵌命令按未知 cwd 解析相对写目标；`sh -c` 等二次 Shell、动态命令名、非法 `+` 或缺失终止符抛 `sh-guard-analysis-error`。 |
| `touch`                                  | 每个文件操作数作为写目标；默认跟随最终符号链接（`entry?=#f`），`-h`/`--no-dereference` 按目录项词法路径裁决（`entry?=#t`）；`-d`/`-r`/`-t` 取值被跳过，`-r` 参考文件不产生写目标。无操作数、动态操作数 fail-closed。                                                                                                                    |
| `cd` 命令                                | 静态可定时更新分析上下文的 cwd（影响后续相对重定向路径解析）；选项参数或动态目录使 cwd 不可定，后续相对写目标标为 `unknown-write-target`。子 shell / 管道成员 / 循环体的 cwd 变更不外泄。                                                                                                                                               |

重定向写目标经 `cd` 跟踪与变量/路径拼接的无副作用静态分析，尽量解析为绝对路径；无法静态确定时标为 `unknown-write-target`，交给 `(gfcode guard policy)` fail-closed（block 命中、allow 不命中）。不执行命令替换、不读会话变量表之外的状态（仅 `getenv` 读环境）。

## 4\. 安全失败

动态命令名、非法节点、非法动态词、损坏的循环/重定向结构、未支持的 `env` 选项，以及 `find` 中不可分析的执行动作（如 `sh -c`、动态内嵌命令名、缺失或非法终止符、动态表达式主项）抛 `sh-guard-analysis-error`。调用方应把它转成 block，而不是猜测命令含义后放行。
