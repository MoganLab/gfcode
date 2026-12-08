# (liii gfsh opts) opts plist 纯工具

从 `eval.scm` 抽出的无内部依赖簇，对 opts plist（偶数长度、key 与 value 交替的关联表）做取值 / 查询 / 子集 / 合并 / 模式映射，以及默认子进程超时与未指定流的 inherit 补缺。

## 设计背景

作为拆分流程的验证点：零内部依赖，可独立测试。`default-timeout` 从命令执行簇上移至此处，用于破「展开 ↔ 命令」依赖环（`expand.scm` 与 `command.scm` 都用到它）。

## 函数分类索引

### 一、取值与查询

- `opts-ref` - 查询 opts plist 中某 key 的值，未声明返回 #f
- `opts-has?` - 检查 opts plist 中是否已声明某 key

### 二、子集与合并

- `filter-opts` - 取 opts plist 中指定 key 的子集（保持原顺序）
- `merge-opts` - 按键覆盖合并（base 优先，fallback 补缺），保持 base 顺序

### 三、模式映射与超时

- `opts-mode-key` - 主选项 → 模式选项（:stdout → :stdout-mode）
- `default-timeout` - 读取默认子进程超时（GFSH_TIMEOUT 环境变量，缺省 3600）
- `inherit-unspecified-streams` - 未显式指定的流补 'inherit

## 使用时导入

```scheme
(import (liii gfsh opts))
```
