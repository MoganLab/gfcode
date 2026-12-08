# (liii gfsh command) command 内建命令

实现 gfsh `command` 内建命令：bash `command [-pVv] name [arg ...]` 子集。

- 执行模式：剥掉 `command` 前缀后按内层命令重新分派（gfsh 无 shell 函数与别名，
  「抑制函数查找」天然成立；内建命令仍在当前 shell 生效）。
- 查询模式：`-v` 打印命令名或可执行文件路径（找不到静默），`-V` 打印
  `name is ...` 详述（找不到报 not found）；分类与 PATH 查找复用
  `(liii gfsh type)`。
- `-p`：当前 PATH 落空时用平台标准 PATH 兜底，不改动宿主环境变量。
- 选项只在第一个命令名之前识别；`--` 结束选项；`--help` 打印用法。

使用时导入：

```scheme
(import (liii gfsh command))
```

## 常见用法示例

```scheme
;; 解析参数（纯函数，不产生输出）
(command-parse-args '("-v" "ls"))   ; => (values 0 'v #f '("ls") #f)

;; 查询模式：-v / -V
(eval-command-query '("cd") 'v #f)  ; 输出 "cd\n"，返回 0
(eval-command-query '("cd") 'V #f)  ; 输出 "cd is a shell builtin\n"，返回 0

;; -p 兜底：在标准 PATH 中查找裸名可执行文件
(command-standard-path-executable "cmd")  ; Windows 下命中 system32 的 cmd.exe
```

执行模式、命令替换、管道与后台成员的分派在 `(liii gfsh eval)` 中完成，
见 `gfsh/tests/liii/gfsh/eval/command-builtin-test.scm`。

## 函数分类索引

### 一、参数解析

- `command-parse-args` - 解析 `[-pVv]` / `--` / `--help`，返回状态、模式与命令名

### 二、查询模式

- `eval-command-query` - 输出 `-v` / `-V` 查询结果并返回退出码

### 三、标准 PATH 兜底

- `command-standard-path-executable` - 在平台标准 PATH 中查找裸名可执行文件
