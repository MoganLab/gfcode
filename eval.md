# `(liii gfsh eval)` 拆分规划

> 状态：**拆分完成**（PR0 与单 PR 合并拆分 PR1 均已落地，见 §7）。
> 本文行号随拆分落地已失效；eval.scm 现保留约 233 行分发器与入口。

---

## 1. 背景与目标

`eval.scm` 当前 1106 行、62 个顶层定义（60 个过程 + 2 个可变状态变量），承担了 sh-stem 求值、参数展开、外部命令派生、重定向作用域、管道、后台任务、脚本读取等全部职责。

**目标**：按内聚簇拆成多个 `define-library`，使每个模块单一职责、可独立测试，且**不改变任何运行时语义**。

**约束**：

- 纯移动（pure move），不顺手改逻辑 —— 每一步 diff 可 review、回归可定位；
- 对外导出面不变（仍只有 `sh-stem-eval` / `sh-stem-eval-file` / `sh-stem-read-all`）；
- 遵循 AGENTS.md 的小 PR 原则，一个 PR 只做一件事；
- 每个新导出函数补 `-test.scm`（`gf check` 的「缺少导出函数的单元测试」规则）。

---

## 2. 现状盘点

### 2.1 外部依赖面

导入 `(liii gfsh eval)` 的只有两处：

- `tools/sh/liii/gfsh/tool.scm`（生产入口）
- `gfsh/tests/liii/gfsh/eval/` 下 11 个测试文件

导出仅 3 个函数 → **拆分是纯内部重构，不破坏 API，现有 11 个测试无需修改**。

### 2.2 内聚簇

| 簇 | 行号 | 行数 | 内容 |
| --- | --- | --- | --- |
| A 命令替换与参数展开 | 43–153 | ~111 | `tokenize-output` `head->string` `eval-command-for-output` `eval-cmd-for-output` `eval-and-split-output` `expand-arg-list` |
| B opts plist 纯工具 | 155–180, 456–515, 674–680 | ~60 | `opts-ref` `opts-has?` `filter-opts` `merge-opts` `opts-mode-key` `inherit-unspecified-streams` |
| C 命令执行 | 182–388 | ~207 | timeout / `command-not-found?` / `eval-external-command` / `eval-command` / `eval-simple-command` / `eval-env-command` |
| D 控制流组合子 | 389–440 | ~52 | `eval-seq` `eval-and` `eval-or` `eval-for-loop` |
| E 重定向 | 442–455, 469–515, 540–721, 932–1038 | ~430 | 节点映射 + `%redirect-frames` 作用域栈（PR0 起用 `redirect-entry` record）+ `eval-redirect` |
| F 管道 | 723–880 | ~158 | `pipe-member->stage` `eval-pipe-stage` `eval-pipe-outer-opts` `eval-pipe` |
| G 后台 / 子 shell | 881–931 | ~51 | `*bg-processes*` `reap-bg-processes!` `eval-bg` `eval-subshell` |
| H 入口 | 1040–1106 | ~67 | 分发器 `sh-stem-eval-with-opts` `sh-stem-eval` `sh-stem-read-all` |

---

## 3. 真正的难点：4 个循环依赖 + 1 处共享可变状态

`define-library` 不支持循环 import，而当前依赖图里有真环。**拆分方案的核心不是"切哪里"，而是"怎么破环"。**

| # | 环 | 现状证据 | 破法 |
| --- | --- | --- | --- |
| 1 | 分发器 ↔ 控制流组合子 | `sh-stem-eval-with-opts`(1040) 调 `eval-seq/and/or`(389/399/413)，后者又调回 `sh-stem-eval-with-opts`(394/403/405/417/419) | **不拆 D**，留在 `eval.scm` |
| 2 | 展开 → 求值 | `eval-cmd-for-output`(99) 调公开的 `sh-stem-eval`(105)；而 C/D/F/G 都依赖展开 | **`expand.scm` 导出函数带 `ev` 回调参数** |
| 3 | 子 shell → 顺序执行 → 分发器 | `eval-subshell`(918) → `eval-seq` → `sh-stem-eval-with-opts` | `eval-subshell` 留在 `eval.scm` |
| 4 | 重定向执行 → 分发器 | `eval-redirect`(1020) / `eval-compound-with-output-port`(986) → `sh-stem-eval-with-opts`(1000/1031) | 二者留在 `eval.scm`，`redirect.scm` 只留**纯映射** |

**隐藏的第 5 个环**：`default-timeout`(182) 定义在 C 簇，却被 A 簇的 `eval-cmd-for-output`(116) 和 F 簇的 `eval-pipe`(827) 使用。若 `expand.scm` 与 `command.scm` 分立，会形成 `expand ↔ command` 环 → **`default-timeout` 必须上移到 `opts.scm`**。

**共享可变状态**：`%redirect-frames`(540) 由 E 写，被 C(`scope-stream-opts`)、F(`eval-pipe-stage`)、`builtin-scope-opts` 读。拆分后变成跨模块隐式状态，语义不变但没有单文件能看清全貌 —— 需在 `redirect-scope.scm` 顶部完整保留现 534–539 行的设计注释，并补嵌套作用域测试（见 §7）。

> PR0 已把帧条目从 `(target . written?)` 点对换成 `(liii gfsh redirect-entry)` 的 `define-record-type`（见 §7 的 PR0 说明），`assoc`/`set-cdr!` 改为按 `redirect-entry-target` 的 `find` 与 `redirect-entry-written?-set!`。拆分到 `redirect-scope.scm` 时直接复用该 record 作为帧条目，语义不变。

---

## 4. 目标模块划分

```
redirect-entry.scm  ← (scheme base)                              5 导出（PR0 已落地）
command-parse.scm   ← os, string, lookup                       4 导出（破 expand↔command 环的叶子库）
opts.scm            ← (liii os)                              7 导出
expand.scm          ← state, resolve, subprocess,
                      command-parse, builtin, opts          2 导出（带 ev 回调）
redirect-scope.scm  ← opts, builtin, path, redirect-entry     8 导出
redirect.scm        ← os, string, state, opts                 5 导出（带 cmd-subst 回调）
command.scm         ← opts, expand, redirect-scope, builtin,
                      type, scoop, lookup, resolve, state,
                      exit, subprocess, command-parse        2 导出（带 ev 回调）
pipe.scm            ← opts, expand, redirect, redirect-scope,
                      resolve, subprocess, subprocess run    1 导出（带 ev 回调）
job.scm             ← expand, redirect, resolve,
                      subprocess                              1 导出（带 ev 回调）
eval.scm            ← 以上全部                               3 导出（不变）
```

依赖图为无环 DAG。`eval.scm` 从 1106 → ~215 行；7 个文件合计 ~1250 行（+16% 为 license / import 样板开销）。

### 4.1 `opts.scm` —— opts plist 纯工具

零内部依赖，最安全，作为拆分流程的验证点。

| 导出 | 说明 |
| --- | --- |
| `opts-ref` | plist 取值，未声明返回 `#f` |
| `opts-has?` | plist 是否声明某 key |
| `filter-opts` | 取 key 子集，保持原顺序 |
| `merge-opts` | 按键覆盖合并（base 优先），保持 base 顺序 |
| `opts-mode-key` | 主选项 → 模式选项（`:stdout` → `:stdout-mode`） |
| `default-timeout` | **从 C 簇上移**，破 expand ↔ command 环；读 `GFSH_TIMEOUT`，缺省 3600 |
| `inherit-unspecified-streams` | 未指定流补 `'inherit`（可选下沉到 command.scm，见 §8） |

### 4.2 `expand.scm` —— 命令替换与参数展开

| 导出 | 签名变化 |
| --- | --- |
| `eval-cmd-for-output` | `(cmd)` → `(cmd ev)` |
| `expand-arg-list` | `(args)` → `(args ev)` |

私有：`tokenize-output`、`eval-and-split-output`（仅模块内使用）。

### 4.3 `redirect-scope.scm` —— 重定向作用域栈（共享 fd 语义）

> 复用 PR0 已落地的 `(liii gfsh redirect-entry)` 作为帧条目类型，不再用 `(target . written?)` 点对。

| 导出 | 用途 |
| --- | --- |
| `redirect-scope-targets` | 本层重定向引入的文件目标及是否覆盖写 |
| `call-with-redirect-frame` | 开作用域：入口即截断覆盖写目标 |
| `redirect-target-written?` | 目标在当前作用域是否已落盘（只认最内层声明帧） |
| `note-redirect-target!` | 登记已落盘 |
| `scope-stream-opts` | 子进程派生前调整流选项 |
| `builtin-scope-opts` | 内建命令的流选项调整 |
| `opts-file-targets` | opts 中指向文件的流目标 |
| `opts-force-append` | 管道各级共享 fd 的追加模式 |

私有：`%redirect-frames`、`note-opts-targets!`、`opts-append-written`。

### 4.4 `redirect.scm` —— 节点 → 流选项的纯映射

| 导出 | 用途 |
| --- | --- |
| `redirect-node?` | 重定向包裹节点判定 |
| `unwrap-redirects` | 剥掉外层重定向包裹 |
| `pipe-member-redirect-opts` | 收集管道成员自带的重定向 opts |
| `redirect-opts` | 单条重定向 → 底层 I/O opts（`>` `>>` `2>` `2>&1` `<` `<<`） |
| `sh-special-form?` | 特殊形式判定（pipe 与 job 共用） |

私有：`stream-opt`、`merge-redirect-opts`、`expand-redirect-target`、`null-device-target?`。

### 4.5 `command.scm` —— 简单命令执行

| 导出 | 用途 |
| --- | --- |
| `eval-simple-command` | 内建分派 + 外部命令派生 |
| `eval-env-command` | `KEY=VAL cmd` 前缀赋值（spec 4.5） |

私有：`ensure-timeout`、`bare-head?`、`command-not-found?`、`remove-stdout-opts`、`eval-external-command`、`parse-env-assignment`。

> 私有项通过 `sh-stem-eval` 间接覆盖（现有 `command-not-found-test.scm` 已是此风格）。

### 4.6 `pipe.scm` —— 内存管道逐级串联

| 导出 | 用途 |
| --- | --- |
| `eval-pipe-node` | 剥外层重定向 + 逐级串联（把 `eval-pipe-outer-opts` 收进模块内，减少一个导出） |

私有：`pipe-member->stage`、`eval-pipe-stage`。

### 4.7 `job.scm` —— 后台任务

| 导出 | 用途 |
| --- | --- |
| `eval-bg` | 异步派生 + 僵尸回收 |

私有：`*bg-processes*`、`reap-bg-processes!`。

### 4.8 `eval.scm` —— 分发器与入口（保留 ~215 行）

保留（均因回调分发器而不拆）：

- 控制流组合子：`eval-seq` `eval-and` `eval-or` `eval-for-loop`（50 行）
- `eval-subshell`（8 行）
- `eval-redirect` + `eval-compound-with-output-port` + `redirect-compound?`（53 行）
- 公开入口：`sh-stem-eval` `sh-stem-eval-file` `sh-stem-read-all`（+ 私有的 `sh-stem-eval-with-opts`）

---

## 5. 破环的关键决定

### 5.1 `ev` 回调参数（环 2）

沿用代码库既有风格 —— `sh-expand-arg` 本来就把 expander 当回调传（`eval.scm:147/368/936`）：

```scheme
(eval-cmd-for-output cmd ev)   ; ev 必须是 sh-stem-eval，不是 sh-stem-eval-with-opts
(expand-arg-list args ev)
```

> ⚠️ **安全关键**：`eval-cmd-for-output`(99) 调的是**公开的** `sh-stem-eval`(105)，内含 `sh-check-safety!`。即命令替换里的嵌套命令也要过安全扫描。若回调误传 `sh-stem-eval-with-opts`，`$(rm -rf /)` 这类嵌套载荷会绕过检查 —— 这是安全回归。
> **PR2 必须专门加一个「嵌套命令替换仍被安全拦截」的测试。**

**需改的 8 个调用点**：

| 行号 | 位置 | 形式 |
| --- | --- | --- |
| 111 | expand.scm `eval-cmd-for-output` | `expand-arg-list` |
| 147 | expand.scm `expand-arg-list` | `sh-expand-arg` 回调 |
| 319 | command.scm `eval-simple-command` | `expand-arg-list` |
| 368 | command.scm `eval-env-command` | `sh-expand-arg` 回调 |
| 429 | eval.scm `eval-for-loop` | `expand-arg-list` |
| 758 | pipe.scm `pipe-member->stage` | `expand-arg-list` |
| 900 | job.scm `eval-bg` | `expand-arg-list` |
| 936 | redirect.scm `expand-redirect-target` | `sh-expand-arg` 回调 |

### 5.2 `default-timeout` 上移（环 5）

见 §3 与 §4.1。`ensure-timeout` 只被 `command.scm` 用，留在该模块私有。

### 5.3 留在 `eval.scm` 的 4 块（环 1/3/4）

见 §4.8。它们全都回调分发器，拆出去需再穿一层回调，得不偿失。

---

## 6. 导出面与测试清单

新增 **26 个导出函数** → 26 个新测试文件。命名沿用现有惯例：`?` → `-p`、`!` → `-bang`。PR0 另为预拆分库 `(liii gfsh redirect-entry)` 补了 5 个测试文件（`make-redirect-entry` `redirect-entry-p` `redirect-entry-target` `redirect-entry-written-p` `redirect-entry-written-p-set-bang`），已随 #156 落地。

| 模块 | 新测试文件 |
| --- | --- |
| `gfsh/tests/liii/gfsh/opts/` | `opts-ref` `opts-has-p` `filter-opts` `merge-opts` `opts-mode-key` `default-timeout` `inherit-unspecified-streams` |
| `gfsh/tests/liii/gfsh/expand/` | `eval-cmd-for-output` `expand-arg-list` |
| `gfsh/tests/liii/gfsh/redirect-scope/` | `redirect-scope-targets` `call-with-redirect-frame` `redirect-target-written-p` `note-redirect-target-bang` `scope-stream-opts` `builtin-scope-opts` `opts-file-targets` `opts-force-append` |
| `gfsh/tests/liii/gfsh/redirect/` | `redirect-node-p` `unwrap-redirects` `pipe-member-redirect-opts` `redirect-opts` `sh-special-form-p` |
| `gfsh/tests/liii/gfsh/command/` | `eval-simple-command` `eval-env-command` |
| `gfsh/tests/liii/gfsh/pipe/` | `eval-pipe-node` |
| `gfsh/tests/liii/gfsh/job/` | `eval-bg` |

现有 `gfsh/tests/liii/gfsh/eval/` 下 11 个测试**无需改动**。

新增测试文件需按 AGENTS.md 在顶部用 `语法` / `参数` / `返回值` 三个小节标题（后跟 `;; ----` 下划线行）记录接口；错误行为说明并入 `返回值`，不要自造 `错误行为` 小节。

---

## 7. PR 序列

PR0 已独立落地；**剩余拆分（原 PR1–PR7）合并为单个 PR 提交**（见下表 PR1）。该 PR 一次性搬移全部 7 个模块 + 收尾，避免多轮 PR 的往返开销。落地前跑 `gf fmt` → 针对性 `gf test` → `gf check` → `gh pr` 让 CI 跑全量（按 AGENTS.md 不在本地跑全量）。

| # | 内容 | 风险 | 关键验证 |
| --- | --- | --- | --- |
| 0 | `redirect-entry.scm`（`<redirect-entry>` record） ✅ 已落地（#156 / 437f935） | 极低（零内部依赖） | 跑通拆分流程；eval.scm 内部 5 处点对/assoc/set-cdr! 换成 record 接线，现有重定向测试全绿 |
| 1 | **一次性合并 PR**：`opts.scm` → `expand.scm` → `redirect-scope.scm` → `redirect.scm` → `command.scm` → `pipe.scm` → `job.scm` + `eval.scm` 收尾 ✅ 已落地（按依赖序逐模块搬移 + 补测试，分 7 个 commit） | 中 | 见下方分模块验证清单 |

**单 PR 内分模块验证清单**（按搬移序，均已落地并针对性测试全绿）：

| 步 | 模块 | 风险 | 关键验证 |
| --- | --- | --- | --- |
| 1a | `opts.scm` ✅ | 极低（零内部依赖） | 7 个测试全绿 |
| 1b | `expand.scm` ✅ | **中（唯一改签名 + 安全语义）** | 嵌套命令替换仍被 `sh-check-safety!` 拦截（command-builtin / expand 测试） |
| 1c | `redirect-scope.scm` ✅ | 中（全局栈跨模块） | 8 个测试含嵌套作用域遮蔽 |
| 1d | `redirect.scm` ✅ | 低 | 5 个测试覆盖 NUL / /dev/null → 'discard |
| 1e | `command.scm` + `command-parse.scm` ✅ | 低 | command-exec 测试 + 4 个 command-parse 测试；新增叶子库破 expand↔command 环 |
| 1f | `pipe.scm` ✅ | 低 | 1 个测试覆盖不短路 + pipefail |
| 1g | `job.scm` + `eval.scm` 收尾 ✅ | 低 | 1 个测试覆盖后台派生；eval.scm 1106 → 233 行 |

> **PR0 说明**（已落地）：原 §3 共享可变状态点出的 `(target . written?)` 点对 +
`set-cdr!` 语义不直观，先用一个零依赖的 `(liii gfsh redirect-entry)` 库把单帧条目做成
`define-record-type`，并在 eval.scm 内部接线（帧仍为 list，`assoc` 改为按
`redirect-entry-target` 的 `find` 查找）。改动自包含于 record 库 + eval.scm 内部，
未来 PR3 `redirect-scope.scm` 可直接复用该 record 作为帧条目。此 PR 为 pure move 之外的
唯一逻辑改动，提前完成以避免拆分时再顺手改逻辑。

---

## 8. 风险与待决问题

### 风险

1. **PR2 的安全回归**（§5.1）—— 整个拆分里唯一有安全含义的改动。
2. **`%redirect-frames` 跨模块隐式状态** —— 语义不变，但拆分后无单文件可看清全貌。缓解：保留设计注释 + 补嵌套作用域测试。
3. **行数膨胀** —— 1106 → ~1250（+16%），全部为 license / import 样板。
4. **26 个新测试文件** —— 最大工作量。`gf check` 会逐个报缺失，按报错驱动逐个补。

### 待决问题

1. `inherit-unspecified-streams`（只被 command 用）与 `ensure-timeout`（同）是否下沉到 `command.scm` 私有？可各省一个测试文件，代价是 `opts.scm` 语义不再纯粹。
2. `command.scm` 的私有项（`eval-external-command` / `command-not-found?` 等）是否额外导出以便直接单测？导出则需补测试，不导出则只能靠 `sh-stem-eval` 间接覆盖。

> 原待决问题 3（「PR1 完成后是否按实际 CI 成本合并后续 PR」）已决：**剩余工作合并为单个 PR**（见 §7），故撤销。

---

## 9. 不做的事

- 不改任何运行时语义（超时、tee、共享 fd、pipefail、127 退出码等全部保持）；
- 不动 `(liii gfsh eval)` 的对外导出面；
- 不顺带重构 `gf check`、不调整全局 `max-tree-depth` 阈值；
- `gfsh/README.md` 的模块结构图随每个新库落地补对应一行（redirect-entry / opts / expand / redirect-scope / redirect / command-parse / command / pipe / job 均已补），拆分完成。
