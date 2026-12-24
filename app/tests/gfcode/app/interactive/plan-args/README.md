# (gfcode app interactive plan-args) 模块函数索引

`(gfcode app interactive plan-args)` 提供 `/plan` 命令参数的严格解析，供 plan 域生命周期与 app 域前台规划控制共用（app 域不依赖 plan 域，plan 域可依赖 app 域）。

`/plan` 只接受空参数、`--auto`、`--quit`、`--do` 三个独立选项；任何附加正文、未知选项或组合选项都返回错误说明，由调用方在产生任何副作用前拒绝并提示用法。任务需进入规划态后作为独立消息提交。

## 函数分类索引

### 参数解析

- `parse-plan-command-args` - 解析 `/plan` 参数，返回 `(values quit? auto? do? error)`；合法时 `error` 为 `#f`，非法时 `error` 为用法说明字符串且各标志为 `#f`
- `plan-command-arg-error?` - 判断返回值中的 `error` 是否为非空参数错误说明

## 补充说明（源码注释迁移）

- 返回 (values quit? auto? do? error)。
- 合法输入 error 为 #f；非法时 error 为用法说明字符串，其余值为 #f。
- 调用方必须在产生任何副作用前依据 error 拒绝并提示用法。
