# (liii gfsh state) 状态与安全管理

负责 gfsh 执行期的变量管理、参数展开与 AST 安全审查（严禁 rm 命令）。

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

;; 示例2：安全检查（rm 命令直接拒绝）
(sh-check-safety! '(rm "-rf" "/"))
;; => 抛出安全异常并指引安装 trash
```

## 函数分类索引

### 一、状态管理

- `sh-var-set!` - 设置环境变量
- `sh-var-ref` - 读取环境变量
- `sh-expand-arg` - 展开变量与命令替换

### 二、安全沙箱

- `sh-check-safety!` - 检查命令 AST 安全性，严禁 rm 执行
