# (liii pi code core session-projection) 模块函数分类索引

`(liii pi code core session-projection)` 提供会话条目到上下文投影的构建与解析能力。

使用时导入：

```scheme
(import (liii pi code core session-projection))
```

## 子库导览

- `state/` - 投影状态汇总
- `context-edit/` - 上下文编辑应用

## 查看函数文档

```bash
gf doc pi-session-path
gf doc pi-context-entries
gf doc pi-build-session-projection
```

## 函数分类索引

### 投影构建
- `pi-session-path` - 构建会话条目路径
- `pi-context-entries` - 解析会话条目为上下文条目
- `pi-build-session-projection` - 构建完整的会话投影


## 补充说明（源码注释迁移）

- 字段访问兼容字符串键与符号键；JSON null 解析为符号 `'null`，与 `#f` 区分。parentId 有效终止：缺失、JSON null 或空字符串都视为根。
- 单遍建立 id -> 条目映射；重复 id 以后写条目为准（同文件追加语义）。前插构建索引返回保持文件顺序的索引（重复 id 时先查到的是最新条目）。文件中最后一条带 id 的条目（追加式写入的实际叶子布局）。
- 从叶子沿 parentId 回溯；visited 集合防环；path 以叶到根顺序收集，终止时在头部接上当前（最顶层）条目即得根到叶顺序；断链与成环均返回已收集路径与中断原因。parentId 与 firstKeptEntryId 的诊断字符串：非字符串时降级描述，不抛异常。显式指定叶子但索引中不存在返回空路径，由调用方决定退化策略。
- 路径上最后一条 compaction 的索引；无压缩时返回 `#f`。在压缩点之前的路径上找 `firstKeptEntryId` 的索引；找不到返回 `#f`；指向压缩点之后的同 id 条目属异常数据不算命中。
- 保留段的 usage 描述的是压缩前的请求。只在投影副本上移除，原始 JSONL 仍用于累计计费，压缩后的新响应仍可用于估算。
- `pi-context-entries` 压缩感知的路径裁剪（对齐上游 `buildContextEntries`）：输入为根到叶顺序的路径条目。无压缩返回路径全部条目与空摘要；有压缩只看最后一条 compaction（其摘要已包含此前的摘要），返回压缩条目 + firstKeptEntryId 到压缩点之前的保留条目 + 压缩点之后的全部路径条目。摘要不构造成消息只随压缩条目作为文本返回；头部用户消息由投影入口统一插入。firstKeptEntryId 缺失/为 JSON null/非字符串/不在压缩点之前的路径上时显式降级为压缩点之后的条目并把原因作为第二返回值（不再静默回退）。
- 头部摘要用户消息的文本（对齐上游 `createCompactionSummaryMessage`）：既有前缀 + 摘要 + 后缀，与压缩层 `pi-compaction-summary-message` 同构。
- 条目类型是否在投影入口的已知集合内：message 参与上下文；compaction 贡献头部摘要；session 为文件头；context_edit 是编辑指令自身不产生消息（见子库 `pi-apply-context-edits`）；model_change / thinking_level_change 只提供会话设置同样不产生消息。首个 compaction 条目的 summary 无则 `#f`。摘要文本的字符串化非字符串降级描述不抛异常。未知类型条目计入诊断不再无声跳过。
- `pi-build-session-context-entries` 投影的条目层入口，纯组合 1201-1204 的能力并补齐 context_edit 与状态导出：1) `pi-session-path` 从叶子沿 parentId 回溯路径（1202）；2) 状态提取从完整路径取最后的 thinkingLevel 与 model（1209）；3) `pi-context-entries` 压缩感知的路径裁剪（1203）；4) context_edit 应用在裁剪结果上删除/替换目标（1208），先于消息构造。返回三部分 `(values entries state diagnostics)`：entries 为当前有效分支的条目列表（根到叶顺序，压缩点保留 + 压缩点之后），compaction 条目保留在列表首位、context_edit 条目已被应用并移除；state 为 `#f` 或 alist（thinkingLevel/thinkingLevelEntryId/model/modelEntryId），状态扫描作用于完整路径压缩不会裁掉压缩点之前的设置；diagnostics 为 alist 汇总路径断链（path-reason）与裁剪降级（trim-reason）两类原因，未知 type 的条目计入 skipped-unknown-types，无法应用的编辑目标 id 计入 ignored-edits。纯函数不读文件不写日志不改写会话文件，所有 I/O 由调用方完成。展示层（恢复会话后的 TUI 历史重建）与模型上下文共用本入口，避免另写一套只供显示、会与模型恢复规则分叉的 JSONL 遍历算法。
- `pi-build-session-projection` 投影入口（对齐上游 `buildSessionProjection`）在条目层入口之上做消息构造：1) `pi-build-session-context-entries` 路径、裁剪、编辑与状态；2) `pi-entry-to-context-messages` 逐条目到消息的映射（1201）。返回三部分 `(values messages state diagnostics)`：messages 为 LLM 上下文消息列表，裁剪返回摘要时头部插入一条用户消息（文本为既有摘要前缀 + 摘要 + 后缀），其后为保留条目的消息（含压缩点之后）；state / diagnostics 与条目层入口一致。纯函数不读文件不写日志不改写会话文件。
