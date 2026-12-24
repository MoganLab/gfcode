# (liii gfsh tool) 命令行工具入口

`gf sh` 子命令的入口实现，串联双向格式转换（--convert）与脚本求值。

使用时导入：

```scheme
(import (liii gfsh tool))
```

## 常见用法示例

```scheme
;; 示例1：运行 CLI 参数处理
(run-gfsh-cli '("-c" "echo hello"))

;; 示例2：格式转换
(run-gfsh-cli '("--convert" "test.bash" "test.sh.stem"))
```

## 函数分类索引

### 一、入口函数

- `run-gfsh-cli` - 执行 gf sh 命令行选项与参数
- `gfsh-main` - 命令行主入口（进入前补齐 HOME）
- `sh-ensure-home!` - Windows 上用 USERPROFILE 补齐缺失的 HOME（已有非空值不覆盖）

## 设计说明

- `sh-ensure-home!`：Windows 原生环境没有 HOME 只有 USERPROFILE。进入 gfsh
  时补齐 HOME（已有非空值不覆盖），本进程及派生子进程都继承它，规避外部
  工具（git/ssh/python 等）依赖 HOME 导致的执行问题。POSIX 不改动；
  USERPROFILE 也缺失时保持现状，由调用方报错。
- `strip-sh-prefix`：跳过命令行里的 `sh`/`sh.exe` 子命令前缀（或
  `gf run liii.gfsh.tool`），返回真正的 gf sh 参数列表。
- `run-gfsh-cli`：以 `(` 开头优先按 stem 节点读；bash 子 shell 文本（如
  `( echo A; echo B )`）不是合法 S-exp，read 失败时回退 bash 解析，不再
  直接抛 read-error 崩溃。`xxx.bash` 先读取文件内容转为 sh-stem 再执行；
  其余分支把全部参数合并为内联 bash 命令解析执行，不静默丢弃首参数之外的
  词（`gf sh echo hi` 的 hi）。
- `run-gfsh-cli-safely`：CLI 入口统一兜底，文件不存在、解析失败等异常转为
  单行可读错误（写 `*stderr*`，避免 Windows 宿主 current-error-port 的退出码
  127 问题）+ 退出码 1，不把 Scheme 栈轨迹砸给用户。`run-gfsh-cli` 本身不兜底，
  `security-error` 等拦截语义对调用方保持可感知。所有执行入口（`gfsh-main`
  与 `gf pi bash` 工具直调）都经这里，HOME 补齐放在此处而非仅 `gfsh-main`，
  保证每条路径都生效。
- `gfsh-command-text`：从 args 中恢复用户输入的 bash 文本（`-c` 取字面量，
  其余分支合并参数），用于 MSYS 重定向报错时构造改写命令。
- `gfsh-msys-rewrite`：MSYS 重定向报错识别，从 error 文案提取被拦截的 MSYS
  target，再用原始命令文本替换出可执行改写命令。s7 symbol-first error 不
  携带可达 irritants，故改从文案解析 target。
- `main`：gf 子命令入口，gf 加载本库后在 rootlet 调用。命令行形如
  `("gf.exe" "sh" "args" ...)`，去掉程序名与 `sh` 前缀后分派。
