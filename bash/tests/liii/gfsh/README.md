# (liii gfsh) 双向转换入口库

gfsh 核心库，统一导出 bash 与 stem 结构之间的双向转换接口。

使用时导入：

```scheme
(import (liii gfsh))
```

## 常见用法示例

```scheme
;; 示例1：正向解析（bash -> stem）
(bash->sh-stem "git status")
;; => '(git "status")

;; 示例2：逆向生成（stem -> bash）
(sh-stem->bash '(git "status"))
;; => "git status"
```

## 函数分类索引

### 一、双向转换

- `bash->sh-stem` - 将 bash 命令行文本解析为 sh-stem 语法树
- `sh-stem->bash` - 将 sh-stem 语法树逆向还原为 bash 文本
