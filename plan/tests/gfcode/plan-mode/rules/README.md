# (gfcode plan-mode rules) 模块函数索引

`(gfcode plan-mode rules)` 提供规划态下的命令安全判定、计划文本解析与完成标记识别。

## 函数分类索引

### 命令安全
- `safe-command?` - 判断 bash 命令字符串在规划态下是否只读且安全
- `planning-tools` - 从工具列表筛出规划态允许的只读工具

### 计划解析
- `plan-lines` - 从助手输出提取最后一个有效计划的编号步骤
- `step-done?` - 判断输出是否标记第 n 步完成
- `plan-complete?` - 判断输出是否声明整个计划已完成
