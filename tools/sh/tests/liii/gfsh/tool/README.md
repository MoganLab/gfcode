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
