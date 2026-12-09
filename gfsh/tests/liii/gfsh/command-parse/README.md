# (liii gfsh command-parse) command 内建参数解析与命令头解析

从 `(liii gfsh command)` 拆出的零内部依赖叶子模块，承载 command 内建的参数解析与命令头查找。

## 设计背景

`command-parse-args` 与 `command-standard-head` 被 `(liii gfsh expand)` 的命令替换用到，若留在 `command`（依赖 `expand`）会形成 `expand ↔ command` 循环依赖。故独立成无内部依赖的叶子库，供 `expand` 与 `command` 同时依赖。

## 函数分类索引

### 一、参数解析

- `command-parse-args` - 解析 command 的参数，返回状态/模式/命令名

### 二、命令头查找

- `command-standard-path-executable` - 在平台标准 PATH 中查找裸名可执行文件
- `command-standard-head` - command -p 兜底：PATH 落空时改用标准 PATH 解析
- `command-not-found?` - 判定裸名命令在 PATH 中是否无可执行文件

## 使用时导入

```scheme
(import (liii gfsh command-parse))
```
