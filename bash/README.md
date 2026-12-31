# bash domain: Bash 与 sh-stem 双向转换规范

`bash` domain 是 gfsh 的双向转换领域库，类比 Goldfish 的 `cmark/`（Markdown 解析领域库）。本模块专职负责 **Bash 命令行文本** 与 **sh-stem 抽象语法树（AST）** 之间的双向无损转换，对应语法解析与逆向代码生成。

本模块独立维护，纯粹处理语法层转换，不与 gfsh 的子进程派生、状态管理、安全沙箱等运行期调度职责混同。

## 1\. 模块结构与对外接口

### 1\.1 模块构成

```
bash/
├── liii/
│   ├── gfsh.scm               # (liii gfsh) 统一入口，导出双向转换函数
│   └── gfsh/
│       ├── lexer.scm          # (liii gfsh lexer) 词法分析器（Bash 文本 -> Token 流）
│       ├── parser.scm         # (liii gfsh parser) 语法分析器（Token 流 -> sh-stem AST）
│       └── stem.scm           # (liii gfsh stem) 逆向生成器（sh-stem AST -> Bash 文本）
└── tests/                     # 单元测试与 43 对成对双向测试资源 (.bash <-> .sh.stem)
```

### 1\.2 核心库接口

使用时导入 `(liii gfsh)`：

```scheme
(import (liii gfsh))

;; 1. 正向解析（Bash -> stem）
(bash->sh-stem "git status")
; => '(git "status")

(bash->sh-stem "git add . && git commit -m \"fix\"")
; => '(sh-and (git "add" ".") (git "commit" "-m" "fix"))

;; 2. 逆向生成（stem -> Bash）
(sh-stem->bash '(git "status"))
; => "git status"

(sh-stem->bash '(sh-or (false) (echo "ok")))
; => "false || echo ok"
```

---

## 2\. Bash 到 stem 的映射规范

本节定义 Bash 文本与 stem 结构的语法映射规则：给定一段 bash 命令文本，解析器判定它能否解析为下述 `sh-` 结构，能则生成对应 stem，不能则视为不可解析并可触发降级。

### 核心设计原则

1. **操作符为 symbol，参数一律为 string 字面量**：命令名（如 `git`、`echo`）以及控制结构操作符（如 `sh-and`）必须是 symbol；命令的所有其余参数（选项 `-l`、子命令 `status`、带空格的文本）统一用 string 字面量表示。这样避免歧义、便于递归解析与序列化。
2. **顶层即命令节点**：顶层表达式就是一个命令节点，无需额外的容器（如 `(root ...)` 或 `(begin ...)`）包裹。
3. **格式化由 `gf fmt` 处理**：stem 格式的折叠与展开、多行闭合括号附带的 `;tag` 注释等，一律交由 `(liii goldfmt stem)` 的 `format-stem-string`（命令行入口 `gf fmt`）排版，转换器只生成规范的 S-exp 数据。
4. **注释通则**：Bash 注释（独立行 `# ...` 与行尾 `cmd # ...`）在解析时直接丢弃，不进入 stem。`#` 仅在词边界起始处视为注释，字符串引号内的 `#` 及紧贴词内部的 `#`（如 `a#b`）视为普通字符，不算注释。
5. **内建命令与外部命令同形**：内建命令（如 `echo`、`cd`）与外部命令（如 `git`、`ls`）在 stem 语法层完全同形，均为命令名为 symbol、参数全为 string 的 list。二者仅在调度执行时有区别，语法层不作区分。

---

### 2\.1 单条命令

最基础的单条命令调用：

| Bash                              | stem                                   | 说明                                     |
| --------------------------------- | -------------------------------------- | ---------------------------------------- |
| `git status`                      | `(git "status")`                       | 单个子命令参数                           |
| `echo hello world`                | `(echo "hello" "world")`               | 多个字面量参数                           |
| `git commit -m "commit message"`  | `(git "commit" "-m" "commit message")` | 带空格的双引号字符串作为单一参数         |
| `ls -l`                           | `(ls "-l")`                            | 选项参数同样作为 string                  |
| `git log --pretty=format:'%h %s'` | `(git "log" "--pretty=format:%h %s")`  | 相邻裸词与引号片段属同一参数，字面量合并 |

**复合词约定**：无空白相邻的裸词、单引号串、双引号串属于同一个 shell word（与 bash 分词一致）。字面片段合并为单个 string；含变量/命令替换的片段组成 `sh-concat`。单引号片段保持字面（不展开），双引号片段允许 `$VAR`/`$(...)` 展开。词首 `~` 仍做波浪号展开，引号内的 `~` 不展开。

---

### 2\.2 命令组合

多条命令通过连接符 `&&`、`||`、`;`、`|`、`!` 与 `if` 组合时，用 `sh-` 前缀的操作符表达，每个操作数都是命令节点。

| Bash                       | stem             | 语义说明                                |
| -------------------------- | ---------------- | --------------------------------------- |
| `A && B`                   | `(sh-and A B)`   | 短路与，前项成功才执行后项              |
| \`A \\                     | \\               | B\`                                     |
| `A ; B`                    | `(sh-seq A B)`   | 顺序执行全部命令，取末条结果            |
| \`A \\                     | B\`              | `(sh-pipe A B)`                         |
| `{ A; B; }`                | `(sh-group A B)` | 当前 shell 命令分组，保留 cd 与变量变更 |
| `if A; then B; else C; fi` | `(sh-if A B C)`  | 条件分支                                |
| `! A`                      | `(sh-not A)`     | 逻辑非，反转命令退出码                  |

示例：

| Bash                                    | stem                                               |
| --------------------------------------- | -------------------------------------------------- |
| `git add . && git commit -m "x"`        | `(sh-and (git "add" ".") (git "commit" "-m" "x"))` |
| \`false \\                              | \\                                                 |
| `cd /tmp ; ls`                          | `(sh-seq (cd "/tmp") (ls))`                        |
| \`ls \\                                 | grep foo\`                                         |
| `if true; then echo a; else echo b; fi` | `(sh-if (true) (echo "a") (echo "b"))`             |
| `if true; then echo a; fi`              | `(sh-if (true) (echo "a") (noop))`                 |
| `! grep x f`                            | `(sh-not (grep "x" "f"))`                          |
| `! true`                                | `(sh-not (true))`                                  |

约定：

- `sh-group` 顺序执行一个及以上命令并返回末条退出码，不创建子 shell；`}` 前必须有 `;` 或换行，支持嵌套及整组重定向；
- 组合子（`sh-and`、`sh-or`、`sh-seq`、`sh-pipe`、`sh-if`、`sh-not`）以 symbol 出现在操作符位置；
- `sh-if` 始终三元，固定为「条件 / then / else」。Bash 中缺省 else 分支时用原语 `(noop)` 占位，表示「什么都不做」；
- `sh-not` 接受单一命令或 `sh-pipe` 为操作数；Bash 中 `!` 优先级高于 `&&`/`||`、低于管道，例如 `! A && B` 解析为 `(sh-and (sh-not A) B)`；
- `sh-and`、`sh-or`、`sh-seq`、`sh-pipe` 接受两个及以上操作数，支持链式表达连续组合（如 `A && B && C`）。

---

### 2\.3 重定向

重定向统一用「**目标在前、命令在后**」的二元操作符：第一个参数是重定向目标（文件路径 string、symbol 或 heredoc 形式），第二个参数是被修饰的命令。

| Bash                | stem                               | 说明                                     |
| ------------------- | ---------------------------------- | ---------------------------------------- |
| `cmd > f`           | `(sh-out f cmd)`                   | stdout 覆盖写入文件 f                    |
| `cmd >> f`          | `(sh-append f cmd)`                | stdout 追加写入文件 f                    |
| `cmd 2> f`          | `(sh-err f cmd)`                   | stderr 写入文件 f                        |
| `cmd 2>&1`          | `(sh-err 'stdout cmd)`             | stderr 合并到 stdout（目标为 `'stdout`） |
| `cmd < f`           | `(sh-in f cmd)`                    | stdin 从文件 f 读取                      |
| `cat <<EOF ... EOF` | `(sh-in (sh-heredoc "...") (cat))` | stdin 从 heredoc 多行内容读取            |
| `cmd <<< "s"`       | `(sh-in (sh-heredoc "s") (cmd))`   | stdin 从 here-string 读取                |

示例：

| Bash                                       | stem                                          |
| ------------------------------------------ | --------------------------------------------- |
| `git status > out.txt`                     | `(sh-out "out.txt" (git "status"))`           |
| `git status >> out.txt`                    | `(sh-append "out.txt" (git "status"))`        |
| `make 2> err.txt`                          | `(sh-err "err.txt" (make))`                   |
| `make 2>&1`                                | `(sh-err (quote stdout) (make))`              |
| `wc -l < in.txt`                           | `(sh-in "in.txt" (wc "-l"))`                  |
| `cmd > /dev/null`                          | `(sh-out "/dev/null" (cmd))`                  |
| `cmd > f 2> g`                             | `(sh-err "g" (sh-out "f" (cmd)))`             |
| `cat <<EOF`<br>`line1`<br>`line2`<br>`EOF` | `(sh-in (sh-heredoc "line1\nline2\n") (cat))` |

约定：

- 目标参数为文件路径时用 string 字面量；`/dev/null` 等特殊路径当作普通路径字符串；
- `2>&1` 中的合并目标表达为 symbol `'stdout`；因为 stem 格式不折叠 quote，文本中写为 `(quote stdout)`；
- `sh-in` 除文件路径外，还支持 `(sh-heredoc "内容")` 表达 heredoc（`<<EOF`）和 here-string（`<<<`）；
- 多流同时重定向（如 `> f 2> g`）使用嵌套表达，外层修饰 stderr、内层修饰 stdout。

---

### 2\.4 后台运行

Bash 中的 `&` 将命令置于后台异步执行。

| Bash       | stem                   |
| ---------- | ---------------------- |
| `cmd &`    | `(sh-bg cmd)`          |
| `A && B &` | `(sh-bg (sh-and A B))` |
| `make &`   | `(sh-bg (make))`       |

约定：

- `sh-bg` 是单参数修饰符，操作数为单条命令或命令组合；
- 仅覆盖基础的后台执行，不涉及复杂 job control 语法（如 `$!`、`jobs`、`fg`、`bg`、`wait %1` 等，此类复杂语法判定为不可解析）。

---

### 2\.5 环境变量

Bash 的前缀环境变量赋值（如 `FOO=bar cmd`）与显式 `env KEY=VAL cmd` 统一映射为 `env` 命令，保持「命令名为 symbol、其余参数为 string」的统一规则。

| Bash                        | stem                                      |
| --------------------------- | ----------------------------------------- |
| `FOO=bar git status`        | `(env "FOO=bar" "git" "status")`          |
| `env FOO=bar git status`    | `(env "FOO=bar" "git" "status")`          |
| `FOO=bar BAZ=qux make test` | `(env "FOO=bar" "BAZ=qux" "make" "test")` |

约定：

- 仅覆盖命令前缀临时环境变量；
- 跨轮次持久变量赋值使用 `sh-set`，变量引用使用 `sh-ref`。

---

### 2\.6 变量赋值与展开

Bash 的 `export` 赋值、裸赋值与变量/命令展开映射为 `sh-set`、`sh-ref`、`sh-concat` 与 `sh-cmd`。

#### 2\.6.1 赋值 `sh-set`

| Bash                     | stem                                                 |
| ------------------------ | ---------------------------------------------------- |
| `export FOO=bar`         | `(sh-set "FOO" "bar")`                               |
| `FOO=bar`                | `(sh-set "FOO" "bar")`                               |
| `export FOO=bar BAZ=qux` | `(sh-seq (sh-set "FOO" "bar") (sh-set "BAZ" "qux"))` |

约定：

- `sh-set` 始终具有 export 语义（对后续命令环境均可见）；
- 参数为变量名与变量值两个 string 字面量。

#### 2\.6.2 展开与拼接

- `sh-ref`：引用变量（支持裸 `$VAR` 与花括号 `${VAR}`，后者用于变量名与相邻字面量需明确边界时）；
- `sh-concat`：将多个静态文本或变量引用拼接为一个字符串；
- `sh-cmd`：执行命令并将其 stdout 按空白分词，返回值列表（对应未引用的 `$(cmd)` 与 `` `cmd` ``）。

| Bash                      | stem                                                    |
| ------------------------- | ------------------------------------------------------- |
| `echo $HOME`              | `(echo (sh-ref "HOME"))`                                |
| `echo ${X}suffix`         | `(echo (sh-concat (sh-ref "X") "suffix"))`              |
| `ls $DIR`                 | `(ls (sh-ref "DIR"))`                                   |
| `ls $DIR/$SUB`            | `(ls (sh-concat (sh-ref "DIR") "/" (sh-ref "SUB")))`    |
| `echo $A-$B`              | `(echo (sh-concat (sh-ref "A") "-" (sh-ref "B")))`      |
| `echo prefix-$VAR-suffix` | `(echo (sh-concat "prefix-" (sh-ref "VAR") "-suffix"))` |
| `echo $(date)`            | `(echo (sh-cmd (date)))`                                |
| `echo \`seq 1 10\`\`      | `(echo (sh-cmd (seq "1" "10")))`                        |

约定：

- `sh-concat` 的操作数按顺序拼接，仅允许 string 字面量、`sh-ref` 或嵌套的 `sh-concat`；
- `sh-cmd` 对应 Bash 未引用的命令替换，返回分词列表；
- `sh-ref`、`sh-concat`、`sh-cmd` 只能出现在命令的参数位置或 `sh-list` 内，不能作为命令名或顶层操作符。
- 逆向生成时，`sh-concat` 中 `sh-ref` 与相邻字面量若会粘连成更长的变量名，则还原为 `${VAR}` 花括号形式（如 `(sh-concat (sh-ref "X") "suffix")` 还原为 `echo ${X}suffix`），保证 `bash → stem → bash → stem` 往返语义不变；`$?` 等单字符特殊参数不加花括号。

#### 2\.6.3 不覆盖的复杂展开

以下展开属于复杂 Bash 语法，解析器判定为不可解析：

- `${VAR:-default}` 等带参数修饰符的参数展开（裸 `${VAR}` 已支持）；
- `"$(cmd)"` 引号包裹的命令替换（不分词整串语义）；
- `$((expr))` 算术展开；
- `$1` / `$@` / `$#` 等脚本位置与特殊参数。

---

### 2\.7 子shell

Bash 的子shell `( A; B )` 映射为 `(gf "sh" ...)`。

| Bash                  | stem                             |
| --------------------- | -------------------------------- |
| `( cd /tmp; pwd )`    | `(gf "sh" (cd "/tmp") (pwd))`    |
| `( A; B )`            | `(gf "sh" A B)`                  |
| `( make; make test )` | `(gf "sh" (make) (make "test"))` |

约定：

- 子shell 中的多条命令作为 `gf "sh"` 的后续 stem 节点参数依次传入。

---

### 2\.8 for 循环

覆盖 Bash 中常见的列表遍历循环：

| Bash                                           | stem                                                                                                  |
| ---------------------------------------------- | ----------------------------------------------------------------------------------------------------- |
| `for x in a b c; do echo $x; done`             | `(sh-for "x" (sh-list "a" "b" "c") (echo (sh-ref "x")))`                                              |
| `for f in a b; do echo $f; touch $f.txt; done` | `(sh-for "f" (sh-list "a" "b") (sh-seq (echo (sh-ref "f")) (touch (sh-concat (sh-ref "f") ".txt"))))` |
| `for x in $(seq 1 10); do echo $x; done`       | `(sh-for "x" (sh-list (sh-cmd (seq "1" "10"))) (echo (sh-ref "x")))`                                  |
| `for x in \`date\`; do echo x\$x; done\`       | `(sh-for "x" (sh-list (sh-cmd (date))) (echo (sh-concat "x" (sh-ref "x"))))`                          |
| `for x in a b $(seq 1 3); do echo $x; done`    | `(sh-for "x" (sh-list "a" "b" (sh-cmd (seq "1" "3"))) (echo (sh-ref "x")))`                           |

约定：

- `sh-for` 三参数：循环变量名 string、值列表 `(sh-list ...)`、循环体节点；
- `sh-list` 操作数为 string 字面量或 `sh-cmd`（命令输出分词展开）；
- C 风格 `for ((...))`、`until`、`break`、`continue` 属于复杂脚本语法，判定为不可解析。

---

### 2\.8.1 while 循环

`while` 循环解析为 `(sh-while cond body)`，与 `sh-if` 结构同构。
解析阶段必须成功产出 `sh-while` 节点：否则 guard 会对任何含 `while` 的
命令整条拦截（无法分析其中命令）。执行层（gfsh）不支持 `while`，会在
`sh-stem-eval` 时明确报错告知用户改用 `for`。

| Bash                                    | stem                                                             |
| --------------------------------------- | ---------------------------------------------------------------- |
| `while true; do echo 1; done`           | `(sh-while (true) (echo "1"))`                                   |
| `while [ $i -lt 10 ]; do echo $i; done` | `(sh-while ([ (sh-ref "i") "-lt" "10" "]") (echo (sh-ref "i")))` |
| `while read line; do echo $line; done`  | `(sh-while (read "line") (echo (sh-ref "line")))`                |

---

### 2\.8.2 case 分支

`case` 解析为 `(sh-case word clause ...)`，每个分支为
`((sh-list pat ...) body)`。与 `sh-while` 同策略：解析阶段必须成功产出
`sh-case` 节点（否则 guard 会对任何含 `case` 的命令整条拦截，无法分析
分支内命令）。执行层（gfsh）不支持 `case`，会在 `sh-stem-eval` 时明确
报错告知用户改用 `if`。

| Bash                                                     | stem                                                                                        |
| -------------------------------------------------------- | ------------------------------------------------------------------------------------------- |
| `case $x in a) echo A ;; esac`                           | `(sh-case (sh-ref "x") ((sh-list "a") (echo "A")))`                                         |
| `case $f in *.scm) echo scheme ;; *) echo other ;; esac` | `(sh-case (sh-ref "f") ((sh-list "*.scm") (echo "scheme")) ((sh-list "*") (echo "other")))` |
| \`case \$x in a\\                                        | b) echo AB ;; (c) echo C ;; esac\`                                                          |

约定：

- 待匹配词与模式走普通词展开路径（`sh-ref`/`sh-cmd` 等）；模式中的
  `*` `?` `[...]` 保留为字面文本，逆向生成时不加引号（保持 glob 语义）；
- 支持多模式 `pat1 | pat2` 与前导 `(pat)` 写法；末分支可省略 `;;`；
- 空分支体（`pat) ;;`）解析为 `(noop)`，逆向生成还原为 `:`；
- bash 4+ 的 `;&` 与 `;;&` fall-through 终止符不支持，解析时直接报
  `value-error`；
- `case`/`esac` 仅在命令位置是保留字，参数位（`echo case`）仍是普通词。

---

### 2\.9 语法原语清单

下表列出 sh-stem 语法树中所有被保留的**特殊语法形式（原语）**。外部命令与内建命令（如 `git`、`ls`、`cd`、`echo`）不是原语，它们统一表现为普通命令节点。

| 类别       | 原语                                                                  | 语法作用                                          |
| ---------- | --------------------------------------------------------------------- | ------------------------------------------------- |
| 命令组合   | `sh-and`、`sh-or`、`sh-seq`、`sh-pipe`、`sh-if`、`sh-not`、`sh-group` | 命令之间的逻辑、管道连接与当前 shell 分组         |
| 重定向     | `sh-out`、`sh-append`、`sh-err`、`sh-in`、`sh-heredoc`                | 输入输出重定向与多行内容                          |
| 后台运行   | `sh-bg`                                                               | 后台异步执行标记                                  |
| 变量与替换 | `sh-set`、`sh-ref`、`sh-concat`、`sh-cmd`                             | 变量写入、引用、拼接与命令替换                    |
| 活动模式   | `sh-glob`                                                             | 标记含未引用 glob 元字符的活动模式（见 2.10）     |
| 循环控制   | `sh-for`、`sh-list`、`sh-while`                                       | 列表遍历与列表容器、while 循环（仅解析不执行）    |
| 分支选择   | `sh-case`                                                             | case 分支（仅解析不执行，分支模式复用 `sh-list`） |
| 占位符     | `noop`                                                                | 空操作占位（如 `sh-if` 缺少 else 分支时）         |
| 子进程宿主 | `gf`                                                                  | 宿主命令入口（用于子shell 与脚本执行）            |
| 引用标记   | `quote`                                                               | 引用 symbol（用于 `(quote stdout)`）              |

### 2\.10 glob 模式标记（`sh-glob`）

Bash 的 pathname expansion（globbing）把 `*` `?` `[...]` 展开为匹配的文件名。
gfsh 执行层与 Guard 不执行该展开，为避免静默把活动模式当作字面路径审批，
解析时把**未引用、未转义**的 glob 元字符所在的词标记为 `(sh-glob <pattern>)`：

| Bash            | stem                          |
| --------------- | ----------------------------- |
| `rm *.log`      | `(rm (sh-glob "*.log"))`      |
| `cat a*.txt`    | `(cat (sh-glob "a*.txt"))`    |
| `ls ?`          | `(ls (sh-glob "?"))`          |
| `cat [abc].scm` | `(cat (sh-glob "[abc].scm"))` |

约定：

- 引号内（`"*.log"`、`'*.log'`）与反斜杠转义（`\*.log`）的通配符是字面字符，
  仍为普通字符串，不产生 `sh-glob`；
- `sh-glob` 逆向生成不加引号，保持活动 glob 语义，往返保持一致；
- `case` 分支模式中的 `*` `?` `[...]` 是模式匹配语义，不是 pathname
  expansion，解析为普通字面字符串，不标记 `sh-glob`；
- 残缺的 `[`（无匹配 `]`）按字面处理，不产生 `sh-glob`；
- 路径形态与 glob 并存时（如 `/*.scm`），`sh-glob` 标记优先于 `sh-path`。

---

## 3\. 双向转换命令行入口 (`gf sh --convert`)

`tools/sh` 提供了 `gf sh --convert` 子命令，作为本模块双向转换能力的 CLI 入口。

### 3\.1 调用规则

| 调用形式                               | 输出目标           | 转换方向    | 说明                      |
| -------------------------------------- | ------------------ | ----------- | ------------------------- |
| `gf sh --convert xxx.bash`             | `stdout`           | Bash → stem | 终端直接查看解析出的 stem |
| `gf sh --convert xxx.sh.stem`          | `stdout`           | stem → Bash | 终端直接查看还原出的 Bash |
| `gf sh --convert xxx.bash yyy.sh.stem` | 文件 `yyy.sh.stem` | Bash → stem | 写入目标 stem 文件        |
| `gf sh --convert xxx.sh.stem yyy.bash` | 文件 `yyy.bash`    | stem → Bash | 写入目标 Bash 文件        |

### 3\.2 判定规则与约定

- 转换方向由**源文件扩展名**决定：
  - 后缀为 `.bash` 时，调用 `bash->sh-stem` 正向解析，生成 stem 格式；
  - 后缀为 `.sh.stem` 时，调用 `sh-stem->bash` 逆向生成，还原出 Bash 命令文本；
- 仅提供单参数时输出至标准输出；提供两个参数时将结果写入第二参数指定的文件；
- `--convert` 仅执行纯文本与 AST 格式转换，不执行任何命令。
