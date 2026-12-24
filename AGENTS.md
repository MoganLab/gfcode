# AGENTS.md

## Library documentation

Run `gf doc` before reading library source code to infer an API.

```bash
gf doc ORG/LIB              # library overview and function index
gf doc ORG/LIB "FUNC"       # documentation and examples for one function
gf doc "FUNC"               # fuzzy search across libraries
gf doc --build-json         # rebuild the index after test files change
gf source ORG/LIB           # print the full source of a library
```

Documentation comes from `tests/`. Keep syntax, parameters, return values, and
error behavior documented at the top of each test file.

### 排查跨库同名导出冲突

多个库可能导出同名标识符（例如 `(liii list)` 与 `(liii os)` 都导出 `remove`，
前者是 2 参数的列表过滤 `(remove pred list)`，后者是 1 参数的删文件
`(remove path)`）。同一文件同时 import 这类库时，后导入者的绑定会覆盖前者，
运行时按错误的 arity 调用会抛 `wrong-number-of-args`，且静态检查难以发现。

排查手段：

- `gf doc "FUNC"` 会列出该函数在各库中的实现与签名，据此判断是否同名歧义。
- `gf source ORG/LIB` 打印某库完整源码，可核对其 `(export ...)` 与各
  `(define (func ...) ...)` 的实际 arity。
- 确认冲突后，用 `(only (liii os) putenv)` 收窄 import，或在 import 端用
  `(rename (liii os) (remove os-remove))` 改名引入，根除运行时覆盖。

### gf check 的静态规则

`gf check` 的 `unit-test` 规则按报错提示修复，**不要去看 `gf check` 的实现**：

- 测试文件顶部文档只认可 `语法`、`参数`、`返回值` 三个小节标题（后跟 `;; ----`
  下划线行）；出现 `错误行为` 等其他小节标题会报 `未知的小节标题【...】`，
  把错误行为说明并入 `返回值` 描述或写成普通 `;;` 正文（不带下划线分隔）。
- `max-tree-depth` 超限（默认 \<= 15）时按报错提示的文件/行号降低该处嵌套层数
  （提取 let\* 中间量、拆辅助函数等），不要改宽全局阈值。
- 其他规则（如 `缺少导出函数 ... 的单元测试`）按提示补对应测试文件或修正归
  属，不要修改 `gf check` 本身。

### no-comment 规则

`no-comment` 禁止源码出现分号行注释、块注释 `#|...|#` 与 datum 注释 `#;`；
文件开头的**连续**注释区（版权头 + 模块说明）豁免，但该连续区内部**不得夹带
空行**——空行会报 `remove blank line between header comments`，直接删除以保持
头部注释连续。`gf fmt` 生成的右括号行尾标记（如 `) ;define`）属豁免标记。
单元测试文件与 `tests/` 下的夹具由规则自动跳过，无需配置豁免。

当前 `gf_check.json` 中该规则对 `bash/`、`gfsh/`、`agent/`、`ai/`、
`code/`、`.gf/`、`guard/`、`highlight/`、`plan/`、`question/`、`tools/`、
`view/`、`web-search/`、`review/` 生效；仅 `app/` 暂以锚定通配 `dir/*` 形式
列入 `excludes.no-comment` 豁免（待对应域注释清理完成后移除）。新增顶层目录时需
同步追加豁免条目，否则其源码会立即受 `no-comment` 约束。注意豁免模式必须用
`dir/*`（含斜杠的通配走 `glob-match?`，仅命中仓库根下该目录）；写成 `dir/` 会
误豁免任意层级的同名子目录（例如 `gfsh/` 会连 `bash/liii/gfsh/` 一并跳过）。

与「源码不加注释」约定一致：实现代码中的说明性注释应迁移到对应单元测试文件
顶部文档小节或 `README.md`，源码只保留文件头部的版权声明与模块说明连续
注释区。

## Tests

```bash
gf test                       # all tests
gf test tests/liii/string/    # tests in a directory
gf test string-test.scm       # one test file
gf test string                # tests whose path contains "string"
gf test --changed-since=HEAD  # changed test files only
gf test -V tests/liii/json/   # full output for failures
```

Test files must end with `-test.scm`.

**测试策略**：不要轻易在本地运行全量测试（`gf test`）。开发和调试时只运行与当前改动相关的针对性测试（如单个测试文件或目录）。策略是先 `gh pr` 提交到 GitHub 触发 CI，然后在等待 CI 的过程中再去运行全量测试。

## Formatting

Run `gf fmt` before committing.

```bash
gf fmt                        # format the repository
gf fmt file.scm               # format one file
gf fmt path/to/dir            # format a directory recursively
gf fmt --changed-since=HEAD   # format files changed since HEAD
gf fmt --check                # check without modifying files
```

Scheme (`.scm`/`.sld`), C++, and stem sources are supported.

## Code style & refactoring

- **保持 `cond` 的可读性优势**：`cond` 擅长平铺分支规则、状态机/循环基线分流以及按参数个数重载分流，结构直观类似决策表。**不要为了缩减代码行数而机械地将清晰的 `cond` 改写为复杂的布尔表达式（`and`/`or`）或增加嵌套 `if`/`let`**。
- **小 PR 原则**：重构 PR 尽量聚焦单文件或单一职责，保证改动自包含且独立可验证，避免跨文件大范围混杂改动。
- **源码不加注释**：实现代码（`.scm`/`.sld` 等）中不要写说明性注释，API 文档与设计说明一律放在对应的单元测试文件（顶部文档小节）和 `README.md` 里。文件顶部的版权声明头（`Copyright ... License ...`）保留，不在此列。
