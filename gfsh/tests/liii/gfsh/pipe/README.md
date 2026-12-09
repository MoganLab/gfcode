# (liii gfsh pipe) 内存管道逐级串联

从 `eval.scm` 抽出的管道簇，把 sh-pipe 节点逐级串联（内存管道），与 `run-pipe` 语义一致。

## 设计背景

`run-pipe` 不支持 per-stage 重定向，故 `eval-pipe` 自行逐级串联：每级 stdout 捕获为字符串作为下一级 `:input`。外层重定向按 bash 作用于整条管道：`:stderr/:stdin/:input` 下发每一级，`:stdout` 只作用于末级输出。中途命令失败不短路，退出码取首个失败码（pipefail）。

`ev` 由调用方传入（公开 `sh-stem-eval`），展开参数与重定向目标时作命令替换回调，避免本模块反向依赖 eval 形成环。

## 函数分类索引

- `eval-pipe-node` - 剥外层重定向 + 逐级串联（把 `eval-pipe-outer-opts` 收进模块内）

## 使用时导入

```scheme
(import (liii gfsh pipe))
```
