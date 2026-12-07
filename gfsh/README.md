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
│       └── state.scm          # (liii gfsh state) 变量表管理、参数展开与安全沙箱
└── tests/                     # 单元测试（eval、builtin、state）
```

### 2\.2 核心库接口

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
2. **内建分派**：若 `cmd` 为内建命令（如 `cd`、`echo`、`type`），由 `(liii gfsh builtin)` 在宿主进程内直接求值：
   - `eval-cd`：直接修改当前进程的工作目录，状态在后续求值中持续保留；
   - `eval-echo`：支持 `-n`（不换行）、`-e`（转义解析如 `\n`、`\t`）及合并选项 `-ne`；
   - `eval-type`：支持 `-afptP` 选项及多参数，查询 shell keyword、builtin、路径与 PATH 可执行文件；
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
| `(noop)`                 | 空操作：不执行任何动作，直接返回 0                      | 占位原语                           |

### 3\.3 重定向求值

重定向原语统一使用「目标在前、命令在后」的二元形式：

| stem 结构                        | 调度语义               | 底层 subprocess 映射                   |
| -------------------------------- | ---------------------- | -------------------------------------- |
| `(sh-out "f" cmd)`               | stdout 覆盖写入文件    | `:stdout "f"`                          |
| `(sh-append "f" cmd)`            | stdout 追加写入文件    | `:stdout "f"` + `:stdout-mode 'append` |
| `(sh-err "f" cmd)`               | stderr 写入文件        | `:stderr "f"`                          |
| `(sh-err (quote stdout) cmd)`    | stderr 合并到 stdout   | `:stderr 'stdout`                      |
| `(sh-in "f" cmd)`                | stdin 从文件读取       | `:stdin "f"`                           |
| `(sh-in (sh-heredoc "...") cmd)` | stdin 从字符串内容读取 | `:input "..."`                         |

多流嵌套时（如 `(sh-err "err.txt" (sh-out "out.txt" cmd))`），调度器递归解开配置，并合并为 subprocess 调用的 I/O 选项。

空设备目标在求值层映射，避免 Windows 上按字面路径落盘误建 `dev/null` 垃圾文件：

| 目标                        | Windows                          | Unix            |
| --------------------------- | -------------------------------- | --------------- |
| `/dev/null`（大小写不敏感） | `:stdout/:stderr 'discard`       | 真实设备路径    |
| `NUL`（大小写不敏感）       | `:stdout/:stderr 'discard`       | 普通文件        |
| `< /dev/null` / `< NUL`     | `:stdin 'null`（Windows 同上）   | 真实设备路径    |

为适配 Agent 的非交互执行环境，未显式提供 stdin（文件重定向或 heredoc）的最外层外部命令不继承宿主 stdin：

- **POSIX**：使用受监控的输入端（`:stdin 'guard`）。只有当命令**实际读取交互 stdin** 时，gfsh 才报 `io-error` 并终止该命令，错误文案会建议改用管道/输入重定向提供输入，或使用命令自身的非交互选项（如 `sudo -n`、`apt-get -y`），不要原样重试。不读取 stdin 的命令（如 `git status`、`ls`）不受影响；gfsh 不识别、不改写任何命令的参数，其他失败的退出码与 stderr 原样保留。
- **Windows**：goldfish 18.11.76 的 guard 哨兵探测在 Windows 上失效，退回 `:stdin 'null`：读取 stdin 的命令立即读到 EOF，不会挂起，也不报错。

管道 `A | B | C` 中仅首级 A 面向宿主的输入端受此限制；B、C 的 stdin 分别接上一级的 stdout，正常读取。后台运行（`sh-bg`）无法监控读取，统一用 `:stdin 'null`。绕过 stdin 直接读 `/dev/tty` 的交互无法拦截，由通用超时机制兑底。

### 3\.4 后台运行求值 (`sh-bg`)

- `(sh-bg cmd)`：使用 `(liii subprocess)` 的 `process-spawn` 异步派生子进程；
- 宿主进程将其登记在内部后台进程表中，立即返回退出码 0，不阻塞等待；
- 进程生命周期由宿主进程管理。

### 3\.5 环境变量与状态维护

1. **临时前缀环境变量**：
   - 形式为 `(env "KEY=VAL" ... "cmd" "args"...)`；
   - 调度器解析出 `=` 前缀赋值，合并到 subprocess 的 `:env` 参数中派生后续命令，不污染宿主全局环境。
2. **持久变量赋值与展开**：
   - `(sh-set "KEY" "VAL")`：由 `sh-var-set!` 校验变量名合法性（`[A-Za-z_][A-Za-z0-9_]*`）并写入宿主变量表（同时同步至系统环境变量）；
   - `(sh-ref "KEY")`：由 `sh-var-ref` 读取变量值，若未定义返回空字符串 `""`；
   - `(sh-concat a b ...)`：递归展开各部分并连接为单一字符串；
   - `(sh-cmd (sub-cmd ...))`：在子进程中求值 `sub-cmd`，捕获其标准输出并按空白符分词，作为参数列表展开。

### 3\.6 for 循环求值 (`sh-for`)

- 形式为 `(sh-for "var" (sh-list items...) body)`；
- 展开 `sh-list` 中的所有项（支持字面量字符串及 `sh-cmd` 分词展开列表）；
- 依次将各项绑定至宿主变量表的 `var` 中，逐次求值 `body`；
- 循环结束后，变量值保留为最后一次迭代的值。

### 3\.7 安全沙箱拦截

- **全树静态扫描**：在公开执行入口 `sh-stem-eval` 处，对整棵 AST 进行一次性全树静态审查（`sh-check-safety!`）；
- **高危命令拦截**：识别并拦截任意嵌套位置的破坏性操作（如恶意 `rm -rf /` 等高危模式），抛出 `security-error` 异常；
- **结构化优势**：直接在语法树的节点和参数上做判定，杜绝了 Bash 纯文本环境下的引号转义、编码绕过等注入漏洞。

---

## 4\. `gf sh` 执行形态与子shell 语义

`gf sh` 命令行工具串接了执行引擎。作为命令节点时，`gf sh` 是唯一允许参数为 stem 节点的特殊形式。

### 4\.1 参数形态

| 形态         | 示例                                      | 说明                           |
| ------------ | ----------------------------------------- | ------------------------------ |
| 运行脚本文件 | `(gf "sh" "build.sh.stem")`               | 读取并执行 `.sh.stem` 脚本文件 |
| 内联单节点   | `(gf "sh" (pwd))`                         | 在子进程中执行该节点           |
| 内联多节点   | `(gf "sh" (cd "/tmp") (pwd))`             | 在子进程中顺序执行多个节点     |
| 内联组合节点 | `(gf "sh" (sh-and (make) (make "test")))` | 在子进程中执行复合逻辑         |

### 4\.2 状态隔离与子shell 规范

Bash 的子shell 语法 `( A; B )` 规定子shell 内部的目录切换和变量变更不得影响外部环境。

gfsh 复用自身作为子进程执行器：

- `(gf "sh" 节点 ...)` 派生全新的 `gf` 子进程来执行传入的节点；
- 子进程内部发生的任何状态变更（如 `cd` 切换目录、`sh-set` 修改变量）自然随子进程结束而销毁，无法回传给父进程；
- 这种设计以极简方式天然契合了 Bash 子shell 的严格隔离语义。

### 4\.3 语法特例说明

- 普通命令的所有参数一律为 string 字面量；
- 仅当首参数为 `"sh"` 时，`gf` 允许后续参数为 stem 节点；调度器通过参数类型（string vs 节点 list）区分“运行脚本文件”与“内联节点执行”。
