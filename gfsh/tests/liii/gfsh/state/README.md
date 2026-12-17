# (liii gfsh state) 状态管理

负责 gfsh 执行期的变量管理与参数展开。

使用时导入：

```scheme
(import (liii gfsh state))
```

## 常见用法示例

```scheme
;; 示例1：变量读写
(sh-var-set! "NAME" "goldfish")
(sh-var-ref "NAME")
;; => "goldfish"
```

## 函数分类索引

### 状态管理

- `sh-home-dir` - 平台 home 目录（Windows 取 USERPROFILE，其它取 HOME；未设置返回 #f）
- `sh-var-set!` - 设置环境变量
- `sh-var-ref` - 读取环境变量
- `sh-expand-arg` - 展开变量与命令替换

### MSYS 路径建议

- `sh-msys-drive-path?` - 判定 MSYS/Git Bash 风格盘符映射路径
- `sh-msys-suggest` - 针对 MSYS 风格路径给出 Windows 风格建议
