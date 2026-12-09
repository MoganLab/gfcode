# (liii gfsh builtin command) command 内建命令

实现 gfsh `command` 内建命令：bash `command [-pVv] name [arg ...]` 子集，含参数解析与命令头查找。

## 语义要点（对照 bash 5.2 实测）

- **执行模式（无 -v/-V）**：剥掉 `command` 前缀后按内层命令正常分派。gfsh 没有 shell 函数与别名，「抑制函数查找」天然成立；内建命令仍在当前 shell 生效（`command cd /` 保留 cwd 变更）。
- **查询模式 -v**：打印命令名（内建/关键字）或可执行文件路径，找不到静默；`-V`：打印 `name is ...` 详述，找不到向 stderr 报 not found。两者都复用 `(liii gfsh builtin type)` 的分类与 PATH 查找，不重复实现。
- **选项边界**：选项只在第一个命令名之前识别（`command ls -v` 的 `-v` 属于 `ls`）；`--` 结束选项；`--help` 打印用法。
- **-p 兜底**：bash 用编译期默认 PATH 保证找到标准工具；gfsh 无编译期 PATH，改为「当前 PATH 落空时用平台标准 PATH 兜底」，不改动宿主环境变量。
- **退出码**：执行模式返回内层命令退出码（找不到 127）；无命令名 0；无效选项 2；查询模式多名字时只要有一个能找到即 0，全部找不到才 1（bash 5.2 实测语义，找不到的名字静默跳过）。

## 安全

`command rm` 会绕过 `sh-check-safety!` 的「按节点头匹配」黑名单，故执行模式在剥掉前缀后对内层命令补做一次安全扫描（见下方 `eval-command`）。各场景对齐实测：

| 场景                              | 行为                       |
| --------------------------------- | -------------------------- |
| `command` + 危险命令              | security-error             |
| `command -p` + 危险命令           | security-error             |
| 嵌套 `command command` + 危险命令 | security-error             |
| 命令替换中的 `command` + 危险命令 | security-error             |
| `command -v` 查询危险命令         | 允许（查询模式不执行命令） |

## 循环依赖处理

执行模式需调用 `(liii gfsh command)` 的通用分派（`eval-simple-command` / `eval-external-command`），而后者又回调本库的 `eval-command`。为打破环，执行模式经 `dispatch` 回调注入：调用方（`(liii gfsh command)` 的 `eval-simple-command`）传入闭包，封装标准 PATH 兜底命中走 `eval-external-command`、其余走 `eval-simple-command` 的分派，本库不直接 import `(liii gfsh command)`。`ev` 仍为公开 `sh-stem-eval`，用于展开参数时的命令替换回调。

## 设计背景

原 `(liii gfsh command-parse)`（参数解析与命令头查找的零内部依赖叶子库）已并入本库：`command-parse-args` 与 `command-standard-head` 被 `(liii gfsh expand)` 的命令替换用到，本库同样不依赖 `expand`/`command`，`expand ↔ command` 环同样不成立。

## 函数说明

### command-parse-args

解析 `command` 的参数（纯函数：不展开、不产生任何输出），返回 `(values status mode p? names message)`：

- `status`：`0` 正常 / `2` 无效选项
- `mode`：`'exec` 执行 / `'v` 简述 / `'V` 详述 / `'help` 打印帮助
- `p?`：是否启用标准 PATH 兜底（`-p`）
- `names`：选项之后的命令名与参数（原样保留，可含未展开的展开节点）
- `message`：需由调用方输出的文本：无效选项为 stderr 报错（`status 2`），`'help` 为 stdout 帮助，其余为 `#f`

非字符串参数一律当作命令名/参数（展开节点由调用方负责展开）。合并短选项（如 `-pv` / `-Vp`）：返回 `(values ok? mode p? bad-char)`，同一选项重复出现时以最后一次为准。

### command-not-found?

裸名命令在 PATH 中无可执行文件时判定为未找到。命中会经 resolve 解析为绝对路径（此时 head 已带路径、`bare-head?` 为 `#f`），故此处只需对仍为裸名的 head 查一次 PATH：落空即报 command not found + 127，对齐 bash 语义，避免把底层 CreateProcess 的 `-2`（无符号 4294967294）原样抛给上层。

### command-standard-head

`-p` 兜底：当前 PATH 落空时改用平台标准 PATH 解析出的绝对路径作命令头；未启用 `-p`、已含路径或标准 PATH 也落空时返回 `#f`，交常规解析。

### command-standard-path-executable

在平台标准 PATH 中查找裸名可执行文件：命中返回绝对路径，落空返回 `#f`。含路径分隔符的名字不做查找（尊重调用者显式指定的路径）。平台标准 PATH 不改动宿主 PATH，仅在当前 PATH 落空时兜底（Windows 取 `SystemRoot`/`WINDIR` 下的 system32 等目录，类 Unix 取 `/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin`）。

### eval-command

command 内建入口：查询模式（`-v`/`-V`）与 `--help` 在本进程求值并遵循重定向；执行模式剥掉前缀后补做安全扫描，再经 `dispatch` 回调重新分派（内建仍在当前 shell 生效）。

签名 `(eval-command args opts ev dispatch)`：

- `ev`：公开 `sh-stem-eval`，内含安全扫描，用于展开参数时的命令替换。
- `dispatch`：`(head-name rest opts std) -> exit-code`，由调用方注入；`std` 为 `-p` 兜底命中的绝对路径或 `#f`，命中走外部派生、否则走内建分派。

### eval-command-query

查询模式（`-v`/`-V`）入口：`names` 须为已展开的字符串列表。无命令名时返回 0（对齐 bash）；多名字时只要有一个能找到即 0，全部找不到才 1（找不到的名字静默跳过，`-V` 另报 not found）。

单名描述（`command-describe-one`）取 `type -t` 的单词输出（keyword/builtin/file）判定类型，找不到返回 `#f`；`-t` 模式对未找到的命令保持静默，故可安全用于存在性判定。一律用 `--` 终止 type 自身的选项解析：待查名字可能形如 `-v`（`command -v ls -v`），否则会被 type 当成自己的选项而报错。`-p` 兜底命中时按 file 处理，取 `type -p` 的路径输出。

## 函数分类索引

### 一、参数解析

- `command-parse-args` - 解析 command 的参数，返回状态/模式/命令名（纯函数）

### 二、命令头查找

- `command-standard-path-executable` - 在平台标准 PATH 中查找裸名可执行文件
- `command-standard-head` - command -p 兜底：PATH 落空时改用标准 PATH 解析
- `command-not-found?` - 判定裸名命令在 PATH 中是否无可执行文件

### 三、command 内建

- `eval-command` - command 内建执行/查询入口（执行模式经 dispatch 回调分派）
- `eval-command-query` - 输出 `-v` / `-V` 查询结果并返回退出码

## 使用时导入

```scheme
(import (liii gfsh builtin command))
```
