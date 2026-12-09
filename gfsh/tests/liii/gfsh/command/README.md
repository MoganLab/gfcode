# (liii gfsh command) command 内建与简单命令执行

实现 gfsh `command` 内建命令的查询/执行分派，以及简单命令与 `KEY=VAL` 前缀赋值执行。

- `command` 内建：bash `command [-pVv] name [arg ...]` 子集。
  - 执行模式：剥掉 `command` 前缀后按内层命令重新分派（gfsh 无 shell 函数与别名，
    「抑制函数查找」天然成立；内建命令仍在当前 shell 生效）。
  - 查询模式：`-v` 打印命令名或可执行文件路径（找不到静默），`-V` 打印
    `name is ...` 详述（找不到报 not found）；分类与 PATH 查找复用
    `(liii gfsh builtin type)`。
  - `-p`：当前 PATH 落空时用平台标准 PATH 兜底，不改动宿主环境变量。
  - 选项只在第一个命令名之前识别；`--` 结束选项；`--help` 打印用法。
- 简单命令执行 `eval-simple-command`：内建分派（cd/echo/type/command/exit/
  true/false/noop）+ 外部命令派生。
- 前缀赋值 `eval-env-command`：`KEY=VAL cmd` 的临时环境变量经 `:env` 传给子进程。

> 参数解析（`command-parse-args`）与命令头查找（`command-standard-head` /
> `command-standard-path-executable` / `command-not-found?`）已拆到
> `(liii gfsh command-parse)`，以打破 `expand ↔ command` 循环依赖。

使用时导入：

```scheme
(import (liii gfsh command))
```

## 常见用法示例

```scheme
;; 查询模式：-v / -V
(eval-command-query '("cd") 'v #f)  ; 输出 "cd\n"，返回 0
(eval-command-query '("cd") 'V #f)  ; 输出 "cd is a shell builtin\n"，返回 0
```

执行模式、命令替换、管道与后台成员的分派在 `(liii gfsh eval)` 中完成，
见 `gfsh/tests/liii/gfsh/eval/command-builtin-test.scm`。

## 函数分类索引

### 一、查询模式

- `eval-command-query` - 输出 `-v` / `-V` 查询结果并返回退出码

### 二、简单命令执行

- `eval-simple-command` - 内建分派 + 外部命令派生
- `eval-env-command` - `KEY=VAL cmd` 前缀赋值（spec 4.5）

### 三、标准 PATH 兜底（转引自 command-parse）

- `command-standard-path-executable` - 在平台标准 PATH 中查找裸名可执行文件
