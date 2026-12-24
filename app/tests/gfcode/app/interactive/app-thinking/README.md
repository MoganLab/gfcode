# (gfcode app interactive app-thinking) 模块函数索引

`(gfcode app interactive app-thinking)` 提供应用层思维链快捷键与选择器交互流程。

使用时导入：

```scheme
(import (gfcode app interactive app-thinking))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- 记录思考等级切换状态到会话文件：与 /model 相同，投递 session\_state
- 任务由后台 worker 落盘；投递失败只提示警告卡片，不回滚界面状态
- 只更新界面的思考等级（状态、footer 与编辑器边框）：
- 不写状态条目、不出提示卡片；供 /thinking 与 /resume 共用
- 设置思考等级的唯一落点：选择器确认、/thinking 参数与 shift+tab 循环
- 均经此生效；仅在与旧值不同且当前模型支持思考时记录一次（off 照常记录）
- 显式修改 thinking 后发布当前 provider/model 的完整最新快照，
- 避免被一个较早的 /model 快照覆盖（保证 /model 联动 thinking 不回归）
- 默认标记：settings.json 未配置时以 medium 为默认（对齐上游）
- Ctrl+T 全局切换思考块显隐（对齐上游 toggleThinkingBlockVisibility）：
- 翻转标志 → 已有卡片即时折叠/展开 → 持久化回调；
- 不产生任何状态提示卡片，折叠/展开的视觉变化即反馈；
- 新建卡片在 app-events 的 %pi-app-handle-thinking-line! 中继承新状态
