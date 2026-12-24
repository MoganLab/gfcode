# (gfcode app cli tui) 测试导览

`(gfcode app cli tui)` 负责 TUI 启动信息提取：页脚显示与 make-pi-app 初始化共用的配置解析。

## 运行测试

```bash
bin/gf test tools/pi/tests/liii/pi/code/cli/app/pi-tui-footer-info-test.scm
```

## 测试文件索引

- `pi-tui-footer-info-test.scm` — `pi-tui-footer-info`：TUI 页脚与初始化配置提取

## 补充说明（源码注释迁移）

- 当前模型的上下文窗口：页脚左下角上下文占比的容量分母
- 从已合并的会话配置中提取页脚展示字段
- 返回 (provider model-id thinking-level supports-thinking default-thinking-level
- config-dir models default-model hide-thinking model-thinking-levels
- context-window)
- default-thinking-level 为 settings.json 里的原始值（未配置时为 #f，
- 由默认级别 medium 兜底）；model-thinking-levels 为 per-model 覆盖表
- 供 make-pi-app 使用（models 为已激活模型列表，供 /model 选择器）
- Ctrl+T 思考块隐藏态：从与上游共用的 settings.json 恢复
- Agent Skills：/skill: 命令开关（默认开启）
- TUI footer 右下角显示实际生效的供应商与模型：与后台 worker 内的解析同源同输入
- （纯本地文件读取，无网络开销），配置解析失败时回退到 CLI 原始参数
- 恢复会话时页脚与后台请求使用同一份合并结果（警告由 flow 在首轮请求前输出）
- 配置解析失败时的兜底：思考级别用默认级别 medium（对齐上游
- DEFAULT\_THINKING\_LEVEL），而不是 off；default-tl 留 #f 表示未配置
