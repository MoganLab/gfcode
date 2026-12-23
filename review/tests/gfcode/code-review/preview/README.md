# (gfcode code-review preview) 模块函数索引

- `pi-review-preview` — 通过宿主 Preview、Select 和 Editor 选择待修复问题。预览不可取消（Esc/Ctrl+C 被忽略），Enter 继续。自定义编号支持 `1,3,5-7`，重复编号按预览顺序去重。选择菜单额外提供“切换到 `/review --auto` 自动修复高优问题”选项，选中时返回 `(auto)`，由交互层映射为高优自动选择并发送修复提示词，用户无需 Esc 即可切到自动模式。
