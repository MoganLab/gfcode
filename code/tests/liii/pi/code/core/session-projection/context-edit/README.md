# (liii pi code core session-projection context-edit) 模块函数分类索引

`(liii pi code core session-projection context-edit)` 提供上下文撤销与替换编辑的应用能力。

使用时导入：

```scheme
(import (liii pi code core session-projection context-edit))
```

## 查看函数文档

```bash
gf doc pi-apply-context-edits
```

## 函数分类索引

### 编辑应用
- `pi-apply-context-edits` - 对上下文条目应用其中的撤销或替换编辑


## 补充说明（源码注释迁移）

- 字段访问兼容字符串键与符号键；与投影主库的 `%ref` 同构（子库不共享内部定义）。条目 id 仅接受非空字符串，其余按缺失处理。
- `context_edit` 条目（上游 `/undo` 的存储形式）承载一次撤销或替换：`{type:"context_edit", targetId, replacement:{content: <字符串|块数组>} | null}`。replacement 缺失或为 JSON null（`(liii json)` 解析为符号 `'null`）表示删除该目标条目整体不进入上下文；replacement 非 null 表示只替换目标消息的 content，role 与其他元数据保留，content 放在 `replacement.content` 里（对齐上游 `ContextEditEntry`），裸字符串/裸数组不是合法形态。多个编辑指向同一目标时路径上最后一条胜出。编辑作用在裁剪之后的条目上且先于消息构造，三套消息构造无需各自处理替换。context_edit 自身不产生消息但属已知类型不计入 `skipped-unknown-types`。
- 删除语义：字段缺失（`%ref` 返回 `#f`）与 JSON null 均是删除；JSON false 因与缺失同形同样按删除处理。replacement 的 content 字段：replacement 不是对象（含裸字符串/裸数组）时返回 `#f`。块数组每个元素都是带非空 type 的对象，空数组合法。可用的替换值：content 为字符串或块数组，其余形态无法规范化视为不可应用。
- 收集裁剪结果中的 context_edit 返回 `(targetId . replacement)` 的前插 alist：后出现的编辑位于表头，因此 assoc 命中的就是"路径上最后一条"（后者胜出）；缺少有效 targetId 的编辑无从应用直接跳过。按 id 在裁剪结果中定位条目，找不到返回 `#f`。
- alist 的键值替换兼容字符串键与符号键保留原键形态，键不存在时以字符串键前插返回新 alist。替换内容规范化取 `replacement.content`：user 可直接用字符串，assistant/toolResult 的 content 要求块数组、字符串规范化为单个 text 块，数组（vector 或 list）统一转为 list 后原样使用。只替换 message 的 content 其余字段（role/stopReason/usage/timestamp）保持不变，返回新条目不就地修改。custom 是扩展状态不是消息，仅 custom_message 的顶层 content 可编辑。
- 在裁剪结果上应用编辑：删除的目标条目移出上下文、替换的目标只换 content，条目顺序由原裁剪结果决定编辑自身不产生条目；无法应用的编辑（目标不在裁剪结果内、目标不是可编辑消息）保持条目原样由 `%ignored-edit-ids` 统一计入诊断。编辑条目自身不进入上下文，删除目标消息保留 compaction 等非消息条目。
- 无法应用的编辑目标 id（去重，保持路径顺序）：目标不在裁剪结果内、目标不是可编辑消息、replacement 类型不可规范化。`pi-apply-context-edits` 应用裁剪结果上的全部 context_edit 返回 `(values 应用后的条目 ignored 目标 id 列表)`：第一值为新条目列表（顺序与原裁剪结果一致，context_edit 自身不保留），第二值为无法应用的目标 id（去重、路径顺序，无则为 `'()`）。
