# (liii gfsh command) 简单命令分派与前缀赋值

实现简单命令的内建分派（cd/echo/type/command/exit/true/false/noop）+外部命令派生，以及 `KEY=VAL` 前缀赋值执行。

- 简单命令执行 `eval-simple-command`：内建分派 + 外部命令派生。`command` 符号经 `(liii gfsh builtin command)` 的 `eval-command` 求值，并注入 `dispatch` 回调（封装标准 PATH 兜底命中走外部派生、其余走内建分派），打破与子库的循环依赖。
- 前缀赋值 `eval-env-command`：`KEY=VAL cmd` 的临时环境变量经 `:env` 传给子进程。
- `eval-command-query`、`command-standard-path-executable` 等由 `(liii gfsh builtin command)` 重新导出（command 内建本体与参数解析已并入该子库）。

> command 内建本体（参数解析 `command-parse-args`、查询 `eval-command-query`、执行入口 `eval-command`、命令头查找 `command-standard-head` / `command-standard-path-executable` / `command-not-found?`）在 `(liii gfsh builtin command)` 子库；原独立的 `(liii gfsh command-parse)` 已并入该子库。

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

### 三、标准 PATH 兜底（转引自 builtin command）

- `command-standard-path-executable` - 在平台标准 PATH 中查找裸名可执行文件
