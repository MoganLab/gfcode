# (liii gfsh redirect) 节点 → 流选项的纯映射

从 `eval.scm` 抽出的重定向映射簇，把单条重定向节点折算为底层 I/O opts（`>` `>>` `2>` `2>&1` `<` `<<`），`eval-redirect` 与管道成员共用同一套映射，保证两处语义一致。

## 设计背景

目标展开经 `sh-expand-arg`，命令替换回调（`cmd-subst`）由调用方传入（即 `(lambda (cmd) (eval-cmd-for-output cmd sh-stem-eval))`），避免本模块反向依赖 eval/expand 形成环。

## 函数分类索引

### 一、节点判定与剥离

- `redirect-node?` - 重定向包裹节点判定
- `unwrap-redirects` - 剥掉外层重定向包裹，取出真正要执行的命令节点

### 二、opts 映射

- `redirect-opts` - 单条重定向 → 底层 I/O opts（\> \>\> 2\> 2\>&1 \< \<\<）
- `pipe-member-redirect-opts` - 收集管道成员自带的重定向 opts

### 三、特殊形式

- `sh-special-form?` - 特殊形式判定（pipe 与 job 共用）

## 使用时导入

```scheme
(import (liii gfsh redirect))
```
