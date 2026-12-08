# (liii gfsh redirect-scope) 重定向作用域栈（共享 fd 语义）

从 `eval.scm` 抽出的重定向作用域簇，承载 `%redirect-frames` 跨模块隐式状态，按 bash 共享 fd 语义管理重定向目标的落盘与追加。

## 设计背景

bash 里 `{ A; B; } 2> f` 在重定向建立时就打开（截断）目标，整组共享同一个已打开的 fd；而 gfsh 逐条命令独立派生——若每条都按 `2>` 的截断模式重新打开同一文件，后一条会抹掉前一条的输出。故在作用域入口按模式预置目标，并记下已落盘的目标，其后的同目标命令改用追加模式。查找只认「声明该目标的最内层帧」，故命令自带的重定向会遮蔽外层同目标。

帧条目复用 `(liii gfsh redirect-entry)` 的 `define-record-type`。

## 函数分类索引

### 一、作用域帧

- `redirect-scope-targets` - 本层重定向引入的文件目标及是否覆盖写
- `call-with-redirect-frame` - 开作用域：入口即截断覆盖写目标
- `redirect-target-written?` - 目标在当前作用域是否已落盘（只认最内层声明帧）
- `note-redirect-target!` - 登记已落盘

### 二、流选项调整

- `scope-stream-opts` - 子进程派生前调整流选项
- `builtin-scope-opts` - 内建命令的流选项调整

### 三、目标收集

- `opts-file-targets` - opts 中指向文件的流目标
- `opts-force-append` - 管道各级共享 fd 的追加模式

## 使用时导入

```scheme
(import (liii gfsh redirect-scope))
```
