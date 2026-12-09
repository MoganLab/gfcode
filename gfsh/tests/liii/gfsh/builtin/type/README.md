# (liii gfsh builtin type) type 内建命令

实现 gfsh `type` 内建命令：按 PATH（与 shell 关键字/内建）解析命令头并报告
其类型与执行路径。Windows 上裸名 `find` 经 sh-lookup-find-path 解析为
scoop 安装的 GNU find，避免误报 System32 原生 find。

使用时导入：

```scheme
(import (liii gfsh builtin type))
```

## 常见用法示例

```scheme
;; 内建 type 查询命令类型
(eval-type '("cd"))              ; 输出 "cd is a shell builtin\n"，返回 0
(eval-type '("-t" "for"))        ; 输出 "keyword\n"，返回 0
(eval-type '("-p" "ls"))         ; 输出文件路径，返回 0
```

## 函数分类索引

### 一、内建命令

- `eval-type` - 显示命令的类型与执行路径信息
