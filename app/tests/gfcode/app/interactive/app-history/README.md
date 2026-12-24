# (gfcode app interactive app-history) 模块函数索引

`(gfcode app interactive app-history)` 提供会话历史重建能力：把目标会话当前有效分支的条目转换为可见的 TUI 卡片，并原子替换聊天区。

使用时导入：

```scheme
(import (gfcode app interactive app-history))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

- 历史卡片构建：`pi-history-build-cards`
- 应用层历史重建：`pi-app-rebuild-history!`

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- 字段访问：兼容字符串键与符号键（会话条目由 JSON 解析而来，键为字符串）
- JSON true 解析为符号 true，布尔字段需同时兼容符号与 #t
- 安全取字段：非 alist 时返回 #f（损坏条目不应让整个重建崩溃）
- 内容块列表：JSON 数组解析为 vector，统一转为 list
- 内容块类型：缺失或非字符串时降级为空串
- 单个内容块的文本：text 块取 text，thinking 块取 thinking
- 文本内容：字符串直接返回；块数组取各块的文本并以换行连接
- （user 消息的 content 是字符串，assistant / toolResult 的 content 是块数组）
- 压缩摘要卡片的标记：与真实用户输入区分，明确这是历史摘要而非新消息
- 工具结果缺失时的终态文案：不留在 pending，也不伪造执行过程
- 工具结果索引：toolCallId → (结果文本 是否错误 details)
- 预扫描一次：结果条目总是晚于调用条目，先建索引才能在创建卡片时定终态。
- 保留 details，供 question 等带结构化详情的专用渲染器复用。
- 思考卡片：内容按行拆开，首行进构造，其余行追加
- 把历史工具结果文本与 details 重建为带结构化详情的结果对象，
- 供 question 等专用渲染器复用；无 details 时直接返回文本。
- 历史工具卡片：由 assistant 的 toolCall 块创建，按 toolCallId 回填结果
- 同一调用只形成一张卡片，结果不另起无上下文的独立卡片
- assistant 内容块 → 卡片：text / thinking / toolCall 按原顺序展示，
- 其余块（如图片）安全跳过
- 历史 bash 执行卡片：命令、输出与退出码取自会话条目本身，
- 不从投影后的用户文本反解；excludeFromContext 只影响模型上下文，
- 此类历史仍要在 TUI 中可见（且不重新执行命令）
- 
- 折叠状态与实时 ! 命令卡片保持一致：同样服从 Ctrl+O 的全局展开偏好，
- 否则同一屏内历史卡片与新卡片会出现两种折叠状态
- 消息条目 → 卡片：user 复用用户卡片，assistant 逐块展开，
- toolResult 只回填工具卡片而不单独成卡
- 条目 → 卡片：compaction 形成摘要卡片，message 按角色分派，
- 其它类型（session 头、状态条目、context\_edit）不产生可见卡片
- pi-history-build-cards：会话条目 → (卡片列表 工具卡片索引)
- 纯函数：不读文件、不改写会话、不触发任何事件
- - cards：按条目顺序排列的展示卡片
- - index：toolCallId → 工具卡片，用于后续事件回填与状态复位
- pi-app-rebuild-history!：用目标会话的历史替换当前聊天区
- 返回 #t 表示重建成功（含空历史），#f 表示失败（当前界面保持不变）
- 先完整读取并转换目标历史，再修改聊天区，避免异常留下半屏新旧混合内容
- 
- 降级规则与模型上下文恢复一致：条目集合来自同一投影入口，未知类型与
- 断链条目按投影诊断降级（跳过而非崩溃），会话文件保持只读不改写；
- 投影诊断由上下文恢复路径写入 stderr，备用屏渲染期间不再向终端写文本。
- 全部转换成功后再替换界面
- 退出时只回显本次新增的卡片，不重复输出刚恢复的历史。
- 复位旧会话的引用：工具卡片索引、thinking 引用与文本选区
- 旧会话的 ! 命令卡片索引一并复位：历史 bash 卡片由条目重建，
- 不复用旧索引，避免后续 bash\_complete 事件回填到已移除的卡片
- 滚动行数缓存失效并定位到末尾
