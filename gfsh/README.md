# gfsh domain: Goldfish Shell 执行引擎规范

`gfsh` domain 是 Goldfish Shell 的求值与调度引擎。本模块专职负责 **sh-stem 抽象语法树（AST）的求值、子进程派生、内建命令分派、状态管理与安全沙箱**，是 Coding Agent 跨平台执行命令的核心后端。

本模块与 `bash` domain 互补：`bash` domain 负责「Bash 文本 ↔ sh-stem 结构」的双向语法转换，`gfsh` domain 负责「sh-stem 结构 → 执行调度」。

---

## 1\. 设计思路与核心机制

### 1\.1 核心痛点

当前 Coding Agent（如 Claude Code、Aider 等）普遍依赖外部 Bash 作为主要工具，但存在两大根本问题：

1. **环境依赖沉重**：在 Windows 等非 Unix 环境下强依赖系统外部 Bash（如 Git Bash 或 WSL），配置复杂，跨平台极为脆弱；
2. **状态丢失与安全失控**：单次独立调用外部 Bash 无法跨轮次保留 `cd`、环境变量等上下文状态；而通过纯字符串拼接命令既易引入转义错误，又难以做到可靠的安全审查与沙箱拦截。

### 1\.2 关键洞察

**LLM 的 Bash 调用本质上只是“单块 CLI 调度”，而不是“编写复杂的 Shell 脚本程序”。**

在绝大多数场景下，LLM 只生成基础命令调用与常用连接符（`&&`、`;`、`|`、`>`、`for` 遍历）。其执行本质是单次即抛的命令求值过程，并不需要完整实现庞大繁琐的 POSIX Shell 规范。

### 1\.3 核心思路：“Bash 外表，S-exp 内核”

`gfsh` 采用“双层解耦”架构设计：

- **对外保留 Bash 接口**：迎合 LLM 的预训练分布与习惯，零学习成本，无语法幻觉；
- **对内转为 S-exp AST**：将命令解析为树状 sh-stem AST，在宿主进程内进行调度与求值；
- **状态与安全内建**：
  - `cd`、环境变量维护由宿主进程内建接管，天然解决跨轮次目录丢失问题；
  - 基于 AST 树结构做静态安全审查与沙箱拦截，彻底告别字符串转义地狱；
  - 外部命令由宿主基于 `(liii subprocess)` 跨平台直接派生，脱离对系统 Bash 的依赖。
- **复杂语法安全降级**：遇到无法解析的复杂 Shell 语法（如复杂脚本逻辑），可安全透传给系统原生 Shell 兜底。

一句话概括：**用 Bash 面对模型，用 S-exp 掌控系统。**

---

## 2\. 模块结构与库入口

### 2\.1 模块构成

```
gfsh/
├── liii/
│   └── gfsh/
│       ├── eval.scm           # (liii gfsh eval) 执行引擎主入口与原语分派
│       ├── builtin.scm        # (liii gfsh builtin) 宿主内建命令（cd、echo 等）
│       ├── exit.scm           # (liii gfsh exit) exit 内建（异常实现非局部跳转）
│       ├── builtin/
│       │   ├── type.scm       # (liii gfsh builtin type) type 内建（命令类型与执行路径查询）
│       │   └── command.scm    # (liii gfsh builtin command) command 内建（参数解析/查询/执行入口，含原 command-parse）
│       ├── eval/
│       │   ├── expand.scm     # (liii gfsh eval expand) 命令替换与参数展开（带 ev 回调，破展开↔求值环）
│       │   ├── redirect.scm   # (liii gfsh eval redirect) 节点→流选项纯映射（> >> 2> 2>&1 < <<）
│       │   ├── command.scm    # (liii gfsh eval command) 简单命令分派（内建分派+外部派生+前缀赋值，注入 dispatch 回调）
│       │   ├── pipe.scm       # (liii gfsh eval pipe) 内存管道逐级串联（pipefail 语义，带 ev 回调）
│       │   └── job.scm        # (liii gfsh eval job) 后台任务（sh-bg 异步派生 + 僵尸回收）
│       ├── redirect-entry.scm # (liii gfsh redirect-entry) 重定向作用域栈的单帧条目（record）
│       ├── opts.scm           # (liii gfsh opts) opts plist 纯工具（取值/查询/子集/合并/模式映射/超时）
│       ├── redirect-scope.scm # (liii gfsh redirect-scope) 重定向作用域栈（共享 fd 语义）
│       ├── resolve.scm        # (liii gfsh resolve) Windows 上裸名 find 指向 scoop 的 GNU find
│       ├── scoop.scm          # (liii gfsh scoop) 命令未找到时的 scoop 安装指引
│       └── state.scm          # (liii gfsh state) 变量表管理、参数展开与安全沙箱
└── tests/                     # 单元测试
```

### 2\.2 核心库接口

**内置 `rm [-rf] [--] 路径…`**：只移入系统回收站。目录需要 `-r`，符号链接不跟随。`-f` 忽略缺失的路径，但不忽略回收失败。处理多个路径时，已成功的条目不回滚。不要用 `/bin/rm` 等显式外部命令来验证这一行为。

实现与测试均为 Scheme。macOS 使用 `/usr/bin/trash`，Linux 使用 `/usr/bin/gio trash`（Debian：`libglib2.0-bin`）。Windows 通过系统 `whoami.exe` 获取当前用户 SID，在源盘已有的 `$Recycle.Bin` 用户目录内写入原路径记录并重命名条目；不支持网络共享、未初始化或不可写的回收站。后端不可用时返回错误，不尝试永久删除。

使用时导入 `(liii gfsh eval)`：

```scheme
(import (liii gfsh eval))

;; 1. 执行 AST 节点
(sh-stem-eval '(echo "hello" "world"))
; => 0 (退出码)

(sh-stem-eval '(sh-and (git "status") (echo "done")))
; => 0

;; 2. 读取并执行脚本文件
(sh-stem-eval-file "build.sh.stem")
; => 退出码
```

---

## 3\. sh-stem 原语调度与求值规范

调度器遍历 sh-stem AST，按操作符分派求值。调度底层以 `(liii subprocess)` 库为核心基础。

### 3\.1 单条命令执行

单条命令表现为 `(cmd "arg"...)`：

1. **参数展开**：求值前，所有参数先经过 `(liii gfsh state)` 的 `sh-expand-arg`，将包含的 `sh-ref`、`sh-concat`、`sh-cmd` 展开为实际字符串；
2. **内建分派**：若 `cmd` 为内建命令（如 `cd`、`echo`、`type`、`exit`），由宿主内建模块在进程内直接求值：
   - `eval-cd`：直接修改当前进程的工作目录，状态在后续求值中持续保留；
   - `eval-echo`：支持 `-n`（不换行）、`-e`（转义解析如 `\n`、`\t`）及合并选项 `-ne`；
   - `eval-type`：支持 `-afptP` 选项及多参数，查询 shell keyword、builtin、路径与 PATH 可执行文件；
   - `eval-command`：`command [-pVv] name [arg ...]` 子集——执行模式剥掉 `command` 前缀后按内层命令重新分派（内建命令仍在当前 shell 生效），`-v`/`-V` 查询模式复用 `type` 的分类与 PATH 查找，`-p` 在当前 PATH 落空时用平台标准 PATH 兜底；选项只在第一个命令名之前识别，`--` 结束选项，`--help` 打印用法；剥掉前缀后补做一次安全扫描，`command rm` 不得绕过沙箱；
   - `eval-exit`：以异常（`gfsh-exit`）实现非局部跳转，从命令树任意嵌套深度立即终止当前 shell 边界并带回退出码（对齐 bash `exit`）；子 shell `( ... )` 与命令替换 `$(...)` 各自捕获隔离，不外泄；
3. **外部派生**：外部命令（如 `git`、`ls`）通过 `(liii subprocess)` 的 `run` 或 `run-either` 跨平台直接派生执行，返回子进程退出码。

### 3\.2 命令组合求值

`sh-` 组合子与 `(liii subprocess)` 调度原语一一对应：

| stem 结构                | 调度语义                                                | 对应实现                           |
| ------------------------ | ------------------------------------------------------- | ---------------------------------- |
| `(sh-and A B ...)`       | 短路与：逐个执行，遇到非 0 立即终止并返回失败退出码     | `run-and` 语义                     |
| `(sh-or A B ...)`        | 短路或：逐个执行，遇到 0 立即终止并返回 0               | `run-or` 语义                      |
| `(sh-seq A B ...)`       | 顺序执行：依次执行全部命令，返回最后一条命令的退出码    | `run-sequence` 语义                |
| `(sh-pipe A B ...)`      | 管道执行：前一命令的 stdout 连接到后一命令的 stdin      | `run-pipe` 语义                    |
| `(sh-if cond then else)` | 条件分支：执行 cond，为 0 时执行 then，非 0 时执行 else | `run-if` 语义（缺省时为 `(noop)`） |
| `(sh-not cmd)`           | 退出码取反：cmd 返回 0 则结果为 1；返回非 0 则结果为 0  | 退出码翻转                         |
| `(sh-group A B ...)`     | 当前 shell 顺序执行分组，保留 cwd 和变量变更            | Bash `{ A; B; }`                   |
| `(noop)`                 | 空操作：不执行任何动作，直接返回 0                      | 占位原语                           |

### 3\.3 重定向求值

重定向原语统一使用「目标在前、命令在后」的二元形式：

| stem 结构                        | 调度语义               | 底层 subprocess 映射                     |
| -------------------------------- | ---------------------- | ---------------------------------------- |
| `(sh-out "f" cmd)`               | stdout 覆盖写入文件    | `:stdout "f"` + `:stdout-mode 'truncate` |
| `(sh-append "f" cmd)`            | stdout 追加写入文件    | `:stdout "f"` + `:stdout-mode 'append`   |
| `(sh-err "f" cmd)`               | stderr 覆盖写入文件    | `:stderr "f"` + `:stderr-mode 'truncate` |
| `(sh-err (quote stdout) cmd)`    | stderr 合并到 stdout   | `:stderr 'stdout`                        |
| `(sh-in "f" cmd)`                | stdin 从文件读取       | `:stdin "f"`                             |
| `(sh-in (sh-heredoc "...") cmd)` | stdin 从字符串内容读取 | `:input "..."`                           |

多流嵌套时（如 `(sh-err "err.txt" (sh-out "out.txt" cmd))`），调度器递归解开配置，并合并为 subprocess 调用的 I/O 选项。
同一 fd 重复重定向时按 bash “靠后写的生效”：AST 里靠后写的在外层，外层整组（主选项 + 模式选项）覆盖内层，
如 `(sh-out "f" (sh-append "f" cmd))` 为覆盖写，不会残留内层的 append 模式。

### 3\.3.1 管道成员重定向

管道成员可以是简单命令、被重定向包裹的简单命令（`cat f 2>/dev/null | head -n 2`），
或 `{ A; B; }` 命令分组（`sh-group`，整组序列化后交给 `gf sh` 子进程执行，
对齐 bash 管道成员的子 shell 语义：分组内 `cd`/变量变更不外泄，整组 stdout 喂下游）。
`command` 内建成员（查询模式 `-v`/`-V` 无法映射为单级子进程）同样整节点序列化后交给 `gf sh` 子进程求值。
`run-pipe` 不支持 per-stage 重定向，
故 `eval-pipe` 自行逐级串联（内存管道），把每级重定向折算为该级 `%run-values` 的 I/O 选项：

| 成员形式                 | 该级语义                                    |
| ------------------------ | ------------------------------------------- |
| `cmd > f` / `cmd >> f`   | stdout 写文件，不再进管道（下游收到空输入） |
| `cmd 2> f`               | stderr 写文件，不直通终端                   |
| `cmd 2>&1`               | stderr 合并进自身 stdout 再喂下游           |
| `cmd < f` / `cmd << EOF` | 输入来自文件/字符串，优先于上游管道输入     |
| `cmd > o 2> e`           | 不同 fd 互不冲突，各自生效                  |

管道**外层**重定向（如 `(sh-err "e" (sh-pipe A B))`，即 bash 的 `A | B 2> e`）作用于整条管道：

- `:stderr` / `:stdin` / `:input` 作为缺省下发给**每一级**（成员自带的同名重定向优先）；
- `:stdout` 只决定**末级**输出去向（中途级 stdout 必须继续喂下游）。

bash 里整条管道共享同一个已打开的目标 fd，而内存管道逐级独立派生；故同一目标文件被多级写入时，
首级按原模式（`2>` 截断）打开，其余级自动改为追加，避免后一级抹掉前一级的输出。

剥完重定向后仍为其他组合子（`sh-and`、`sh-pipe`、`gfsh` 子 shell 等）的成员无法映射为单级子进程，报可读 `value-error`。

空设备目标在求值层映射，避免 Windows 上按字面路径落盘误建 `dev/null` 垃圾文件：

| 目标                        | Windows                        | Unix         |
| --------------------------- | ------------------------------ | ------------ |
| `/dev/null`（大小写不敏感） | `:stdout/:stderr 'discard`     | 真实设备路径 |
| `NUL`（大小写不敏感）       | `:stdout/:stderr 'discard`     | 普通文件     |
| `< /dev/null` / `< NUL`     | `:stdin 'null`（Windows 同上） | 真实设备路径 |

### 3\.4 后台运行求值 (`sh-bg`)

- `(sh-bg cmd)`：使用 `(liii subprocess)` 的 `process-spawn` 异步派生子进程；
- `command` 内建与组合子一样序列化为 stem 交给 `gf sh` 子进程整体后台执行；
- 宿主进程将其登记在内部后台进程表中，立即返回退出码 0，不阻塞等待；
- 进程生命周期由宿主进程管理。

### 3\.5 环境变量与状态维护

1. **临时前缀环境变量**：
   - 形式为 `(env "KEY=VAL" ... "cmd" "args"...)`；
   - 调度器解析出 `=` 前缀赋值，合并到 subprocess 的 `:env` 参数中派生后续命令，不污染宿主全局环境。
2. **持久变量赋值与展开**：
   - `(sh-set "KEY" "VAL")`：由 `sh-var-set!` 校验变量名合法性（`[A-Za-z_][A-Za-z0-9_]*`）并写入宿主变量表（同时同步至系统环境变量）；
   - `(sh-ref "KEY")`：由 `sh-var-ref` 读取变量值，若未定义则报错 `gfsh: KEY: unbound variable`；已定义为空字符串时正常展开为空；
   - 不支持 `${KEY:-default}`、`${KEY-default}` 等默认值展开语法，解析时直接提示不支持；
   - `(sh-concat a b ...)`：递归展开各部分并连接为单一字符串；
   - `(sh-cmd (sub-cmd ...))`：在子进程中求值 `sub-cmd`，捕获其标准输出并按空白符分词，作为参数列表展开。

### 3\.6 for 循环求值 (`sh-for`)

- 形式为 `(sh-for "var" (sh-list items...) body)`；
- 展开 `sh-list` 中的所有项（支持字面量字符串及 `sh-cmd` 分词展开列表）；
- 依次将各项绑定至宿主变量表的 `var` 中，逐次求值 `body`；
- 循环结束后，变量值保留为最后一次迭代的值。

### 3\.7 不支持的控制流：while 与 case

`while` 与 `case` 在解析阶段分别产出 `sh-while` / `sh-case` 节点（避免
guard 对含它们的命令整条拦截，无法分析内部命令），但执行层不支持：

- `sh-stem-eval` 遇到 `sh-while` 报
  `gfsh: 'while' loop is not supported, please use 'for' loop syntax`；
- `sh-stem-eval` 遇到 `sh-case` 报
  `gfsh: 'case' syntax is not supported, please use 'if' syntax`。

### 3\.8 不支持 pathname expansion（globbing）

Bash 的 globbing 会把未引用的 `*` `?` `[...]` 展开为匹配的文件名，执行结果
依赖文件系统当前状态，与 gfsh「静态安全审查、不接触 FS」的设计冲突。
解析阶段把含未引用 glob 元字符的词标记为 `(sh-glob <pattern>)`，执行层
在执行任何命令前全树预检，发现 `sh-glob` 立即报错：

`gfsh: pathname expansion (globbing) is not supported; quote or escape the pattern to pass it literally`

- 预检发生在 `sh-stem-eval` 公开入口，整棵树扫描后才求值，前序命令不会
  先产生副作用；
- 引号或反斜杠保护的通配符是字面字符，不受影响；
- 需要批量操作时改用显式列出文件、`for f in a b c` 或 `find ... -exec`。

---

## 4\. `gf sh` 执行形态与子shell 语义

`gf sh` 命令行工具串接了执行引擎。`gf` 始终作为普通外部命令派生子进程执行，不再有任何特殊形式语义；bash 子shell `( ... )` 在 AST 层用内部标记 `gfsh` 承载。

### 4\.1 参数形态

| 形态         | 示例                                   | 说明                                         |
| ------------ | -------------------------------------- | -------------------------------------------- |
| 运行脚本文件 | `(gf "sh" "build.sh.stem")`            | 派生外部 `gf` 子进程执行 `.sh.stem` 脚本文件 |
| 内联单节点   | `(gfsh (pwd))`                         | 在本进程内求值该节点（子shell 隔离 cwd）     |
| 内联多节点   | `(gfsh (cd "/tmp") (pwd))`             | 在本进程内顺序执行多个节点（子shell）        |
| 内联组合节点 | `(gfsh (sh-and (make) (make "test")))` | 在本进程内执行复合逻辑（子shell）            |

### 4\.2 状态隔离与子shell 规范

Bash 的子shell 语法 `( A; B )` 规定子shell 内部的目录切换和变量变更不得影响外部环境。

`( ... )` 由 parser 解析为 `(gfsh 节点 ...)`，在求值时在本进程内执行并用 `dynamic-wind` 隔离 cwd：

- 子shell 内部发生的 `cd` 切换在求值结束后由 `dynamic-wind` 恢复原 cwd，不得外泄；
- 中途报错（如安全拦截、非法节点）时 cwd 仍须恢复；
- `gfsh` 仅为 AST 内部标记，不是真实可执行文件，永远不会被当作外部命令派生。

### 4\.3 当前 shell 命令分组

`{ A; B; }` 由 parser 解析为 `(sh-group A B)`，与 `(gfsh ...)` 子shell 节点严格区分：

- 在当前 shell 顺序执行，返回最后一条命令的退出码；
- `cd` 和 `sh-set` 的修改在分组结束后保留，不调用子shell 的 cwd 恢复逻辑；
- 整组 stdout 重定向期间共享同一个输出端口，保证多条内建命令输出不会相互覆盖；
- 反向转换生成 `{ A; B; }`，保留 `}` 前必需的分号；
- 作为管道成员时（`{ A; B; } | cmd` / `cmd | { A; B; }`）整组序列化后交给 `gf sh` 子进程执行，
  对齐 bash 管道成员在子 shell 中运行的语义，分组内 `cd`/变量变更不外泄。

### 4\.4 语法特例说明

- 普通命令的所有参数一律为 string 字面量；
- `gf` 始终作为普通外部命令派生，可出现在管道/命令替换/后台等任何简单命令位置；
- `gfsh` 是子shell 专用内部标记，不能作为管道成员（在本进程求值，无法映射为子进程命令），出现在管道中时报可读 `value-error`。
