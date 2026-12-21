# (gfcode plan-mode rules) 模块函数索引

`(gfcode plan-mode rules)` 提供规划态下的工具列表裁剪、计划文本解析与完成标记识别。

规划态保留 write / edit：路径限制由 guard 临时叠加层负责（见 `(gfcode plan-mode policy)`），工作区与其他外部目录的写入被 policy 拦截，仅系统临时目录可写；bash 不再硬拦截、不再有命令白名单判定，本模块不再导出 `safe-command?`。

## 函数分类索引

### 工具列表

- `planning-tools` - 从工具列表筛出规划态允许的工具（保留 write / edit，实际写入由 guard 限制在临时目录）；自动模式（`auto?` 为真）额外排除 `questionnaire`

### 计划解析

- `plan-lines` - 从助手输出提取最后一个有效计划的编号步骤
- `step-done?` - 判断输出是否标记第 n 步完成
- `plan-complete?` - 判断输出是否声明整个计划已完成
