# (gfcode guard command git)：git 参数解析与写权限

本模块把 `git` 的参数静态解析为全局选项、子命令及子命令参数，并据此产生写权限请求。git 子命令的写目标与 `rm` / `mv` / `cp` / `sed` 不同：写目标不一定直接出现在参数里，也可能是**整个工作树**或**仓库元数据目录**（`.git`）。本模块只做参数结构与仓库定位的静态分析，不执行 git、不调用子进程、不读取分支/提交/差异状态、不判断实际文件变化。

## 1. 设计原则

git 命令按语义判断是否写操作，不判断实际执行结果：

- `git switch main` 与 `git checkout main` 统一视为**潜在工作树写入**，即使当前已在 `main`、两分支文件完全一致、或目标分支不存在，也产生工作树写权限。
- `git status` / `git log` / `git diff` / `git show` / `git grep` / `git rev-parse` 等只读查询不产生写权限（其显式重定向写目标由 walker 统一处理）。
- 不调用 `git status` / `git rev-parse` 等子进程辅助分析；不读取分支、提交历史或文件差异。

## 2. parse-git

```scheme
(parse-git argv) ; => 关联列表
```

`argv` 为已静态展开的参数列表：静态参数为字符串，动态参数以 `#f` 占位。

返回带标签的关联列表：

| 键              | 类型       | 含义                                                                                         |
| --------------- | ---------- | -------------------------------------------------------------------------------------------- |
| `c-dirs`        | 字符串列表 | `-C` 累计的目录参数（自然顺序）。                                                             |
| `git-dir-arg`   | 字符串/#f  | `--git-dir` 指定的 Git 元数据目录。                                                          |
| `work-tree-arg` | 字符串/#f  | `--work-tree` 指定的工作树根目录。                                                            |
| `subcommand`    | 字符串/#f  | 首个非全局选项参数；动态（`#f`）或全部被全局选项消费时为 `#f`。                               |
| `args`          | 列表       | 子命令之后的参数（自然顺序），静态为字符串，动态为 `#f`。                                     |

### 全局选项识别

git 的全局选项出现在子命令之前，且部分会消费后续参数，必须先剥离再定位子命令：

- `-C <path>`、`-c <name>=<value>`：消费后续一个参数的短形式；`-C<path>` / `-c<...>` 粘连形式同样识别。`-C` 计入 `c-dirs`，`-c` 不计入（仅取值跳过）。
- `--git-dir <path>` / `--git-dir=<path>` / `--work-tree <path>` / `--work-tree=<path>`：记录到 `git-dir-arg` / `work-tree-arg`，影响仓库与工作树定位。
- `--config-env=<name>=...`、`--exec-path[=<path>]`：消费取值但不计入定位参数。
- `--no-pager`、`--no-replace-objects`、`--literal-pathspecs`、`--bare`、`-p` / `--paginate`、`-P` / `--no-pager`：不消费后续参数的全局开关。
- `-C` / `-c` 等取值参数为动态（`#f`）时，已消费位置标记为动态，后续解析仍可继续；任一 `-C` 目录参数动态则工作树定位 fail-closed。
- `--` 之后全为子命令参数（无全局选项）。

### 动态参数语义

- `git switch $BRANCH`：分支名动态，但工作树位置可定，仍产生工作树写权限（`args` 含 `#f`，walker 标记 `dynamic-args?` 为真，policy 按需 fail-closed）。
- `git -C $DIR switch main`：`-C` 目录参数动态，工作树位置不可定，产生 `unknown-write-target`。
- `git $COMMAND`：子命令动态，无法判断是否涉及写入，保守产生 `unknown-write-target`。

## 3. 仓库与工作树定位

`git-permissions` 需要确定工作树根目录与 Git 元数据目录，二者可能是不同路径（worktree / `--git-dir` 显式指定等）。定位规则：

1. 以 walker 跟踪的当前 cwd 为起点（见 `../walk-ctx/README.md`）。
2. 依次应用 `c-dirs`（`-C`）参数（相对前一个目录解析，连续 `-C` 累计），仅影响本次 git 调用，不外泄到后续命令。
3. 显式 `--work-tree`（`work-tree-arg`）、`--git-dir`（`git-dir-arg`）直接采用指定路径。
4. 未显式指定时，从定位后的目录向上查找 `.git`：目录 → 普通仓库，工作树为 `.git` 的父目录；文件 → 读首行 `gitdir: <path>`，解析 worktree / submodule 的独立 gitdir，工作树为 `.git` 文件所在目录。
5. 向上到根都没有 `.git` 时：仓库定位失败，工作树写权限标记 `unknown-write-target`。
6. 任何 `-C` 目录参数或路径展开为动态、`.git` 文件内容无法解析时，写目标标记 `unknown-write-target`，交由 policy fail-closed。

定位只做文件系统探测（读目录、读 `.git` 文件首行），不创建子进程，不依赖 `GIT_DIR` 等环境变量。

## 4. git-permissions

```scheme
(git-permissions parsed cwd) ; => 权限请求列表
```

`cwd` 为 walker 提供的当前分析目录（字符串），用于解析 `-C` 相对路径与向上查找 `.git`。本函数不修改 cwd 状态。

- 只读子命令（`status` / `log` / `diff` / `show` / `grep` / `rev-parse` / `blame` / `ls-files` / `cat-file` 等）：返回 `'()`。
- 工作树写入子命令（首版仅 `switch` / `checkout`）：定位工作树根目录与 Git 元数据目录，各产生一条写权限（`entry?` 为 `#f`，按目录写穿透路径解析）。
  - `checkout -- <path>` / `checkout <path>` 形式首版也按整个工作树写入处理，后续再细化为指定路径权限。
- 子命令动态或仓库定位失败时产生 `unknown-write-target`。

权限请求为 `sh-guard-permission` 记录（`kind` 固定 `'write`，`path` 为字符串或 `'unknown-write-target`），由 walker 统一转换为写目标后参与路径规则裁决。工作树根目录与 Git 元数据目录各成独立 invocation，任一越界即整体 block。

## 5. 首版支持范围

首个 PR 聚焦 Git 解析框架与分支切换：

- 完整的全局选项解析（`-C` / `-c` / `--git-dir` / `--work-tree` / 开关类）。
- 工作树与 Git 元数据目录定位（普通仓库、子目录、连续 `-C`、显式路径、独立 worktree）。
- `switch` / `checkout` 识别为潜在工作树写入。
- 只读查询子命令返回无写权限。

以下留待后续 PR：

- `reset --hard` / `merge` / `rebase` / `pull` 等整体工作树写入。
- `restore` / `git rm` / `git mv` / `checkout -- <path>` 的指定路径写入。
- `add` / `commit` / `fetch` / `reset --soft` 的仓库元数据写入。
- `clone` / `init` / `worktree add` 的目录创建。
- `diff --output` / `archive -o` 的显式输出文件。
- `push` 的远端副作用（不属于本地路径权限模型，另行规划）。
- `branch` / `tag` / `stash` / `config` 等读写模式混合子命令的细分。
- 工作树内受单独保护的子目录的细粒度匹配。

## 6. 与默认策略的关系

git 接入 walker 后，工作树写入与 Git 元数据写入作为写目标参与 `block.bash.outside-workspace`（priority 20，`pathPrefixNegate`）与 `allow.bash.tmpdir`（priority 30，`@tmpdir`）的路径裁决：

- 工作区内 git 分支切换（工作树与 `.git` 均在工作区内）放行。
- `git -C ../other switch main` 工作树越出工作区即拦截，临时目录内的目标可由 `allow.bash.tmpdir` 放行。
- `git -C $DIR switch main` 动态目录 fail-closed 拦截。
- `git $CMD` 子命令动态 fail-closed 拦截。
- 只读子命令不受路径策略约束。
- 自定义策略（如规划/审查模式叠加工作区内禁止 Bash 写）可拦截工作区内分支切换，与 `edit` / `write` 一致。

git 命令自身的重定向写目标（如 `git log > ../out.txt`）仍由 walker 统一提取，与 git 写目标各成独立 invocation，任一越界即整体 block。


## 补充说明（源码注释迁移）

- `parse-git`：全局选项剥离与子命令定位。处理子命令前的全局选项/子命令首词，返回更新后的累加态。消费取值型全局选项（`-C` / `-c` / `--git-dir` / `--work-tree` 等）。
- 仓库与工作树定位：把 `find-git-upward` 的 `'dir` 结果解析为 `(work-tree . git-dir)`；`'file` 结果解析为 `(work-tree . git-dir)`，work-tree 相对 cwd。从 base 向上查找 `.git` 并解析为 `(work-tree . git-dir)`，失败为 `(#f . #f)`。仅显式 `--work-tree`：git-dir 取其下 `.git`（或向上查找）。返回 `(work-tree . git-dir)`，定位失败为 `(#f . #f)`。
- `git-permissions`：显式 `--git-dir` 与 `--work-tree` 直接采用指定路径；仅显式 `--git-dir`：work-tree 取 `.git` 的父目录；仅显式 `--work-tree`：git-dir 取其下 `.git`（或向上查找）；未显式指定：从 `-C` 后的目录向上查找 `.git`。
