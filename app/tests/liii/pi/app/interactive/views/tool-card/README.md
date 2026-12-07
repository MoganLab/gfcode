# (liii pi app interactive views tool-card) 模块函数索引

`(liii pi app interactive views tool-card)` 提供工具调用卡片组件（工具名、参数、状态、输出与展开状态）。

使用时导入：

```scheme
(import (liii pi app interactive views tool-card))
```

## `<tool-card>` record 字段说明

`make-tool-card` 返回的是 TUI 组件（component），其 `component-data`
存放 `<tool-card>` record，保存一次工具调用的全部可变状态。
pending 卡片在 start/update/end 事件间复用同一 record。字段含义如下：

| 字段 | 类型 / 初始值 | 含义 |
| --- | --- | --- |
| `tool-name` | 字符串 | 工具名（如 `"bash"`、`"read"`、`"write"`、`"edit"`、`"grep"`、`"find"`、`"ls"`）。决定渲染路径：bash 走专用渲染（含计时行），其余工具走通用卡片渲染；也决定折叠态预览行数与 diff 是否适用（仅 write/edit）。创建后不变。 |
| `args` | 任意（通常为 alist） | 工具调用参数，经 `format-tool-call-segments` 渲染为卡片标题（粗体工具名 + accent 路径等分段）。创建后不变。 |
| `status` | 符号：`'pending` / `'success` / `'error` | 调用状态。仅由卡片背景色表达：pending 灰蓝、success 绿、error 红。由 `tool-card-set-complete!` 按 `is-error?` 置为 success/error。 |
| `result` | 字符串或 `#f` | 工具输出文本。流式更新经 `tool-card-set-output!` 写入，完成时经 `tool-card-set-complete!` 写入最终结果；无 diff 时作为卡片正文渲染。 |
| `expanded?` | 布尔，初始 `#f` | 展开状态。展开态显示完整输出（不受折叠预览行数限制）。鼠标左键点击（工具已完成，或运行中带 Elapsed 提示的 bash）或 `tool-card-set-expanded!`（Ctrl+O 全局切换）翻转。 |
| `started-at` | 毫秒时间戳或 `#f` | 开始时间（`%tool-now-ms`）。仅当以 `'pending` 状态创建时自动记录，否则为 `#f`；可用 `tool-card-set-started-at!` 补写。用于 bash 运行中的 `Elapsed ...` 计时。 |
| `ended-at` | 毫秒时间戳或 `#f` | 结束时间，由 `tool-card-set-complete!` 记录。当 `duration-ms` 缺失时用于兜底计算 bash 的 `Took ...` 耗时。 |
| `duration-ms` | 数值（毫秒）或 `#f` | 调用耗时。可经 `make-tool-card` 的可选参数或 `tool-card-set-complete!` 传入，用于 bash 完成后的 `Took ...` 文本。 |
| `render-cache` | `(key . lines)` 或 `#f` | bash 原始输出的渲染行缓存，键为 `(revision width expanded?)`，避免每帧重复折行/截断输出。 |
| `card-render-cache` | render-cache 对象 | 整张卡片的渲染行缓存。键含 revision、status、width、expanded?、计时文本、全局主题 revision 及高亮视图的 revision/status/diff-status，命中则直接复用渲染行。 |
| `diff-status` | `#f` / `'ready` / `'skipped` | write/edit 的 diff 应用状态：`#f` 尚未应用（pending 时延迟应用）；`'ready` diff 已就绪并作为正文渲染；`'skipped` 已放弃（如无行数统计）。非 write/edit 或已终态的重复 diff 会被忽略。 |
| `diff-text` | 字符串或 `#f` | write/edit 的原始 unified diff 文本，`diff-status` 为 `'ready` 时优先于 `result` 作为卡片正文，并交给高亮视图着色。 |
| `added-lines` | 数值或 `#f` | diff 新增行数，与 `removed-lines` 一起生成标题旁的 `+N -N` 统计徽标。 |
| `removed-lines` | 数值或 `#f` | diff 删除行数，同上。 |
| `highlight-view` | highlight-view 对象 | diff 的异步语法高亮视图（`%new-highlight-view` 创建）。其 revision/status 参与整卡缓存键；应用新 diff 时经 `%highlight-reset!` 重置。 |
| `revision` | 整数，初始 `0` | 渲染内容指纹。各 setter（set-output!/set-complete!/set-expanded!、diff 应用、点击展开）自增，缓存键以它代替对 args/result/diff-text 等大字段的 `equal?` 深比较（#123）。 |

注意：`tool-card-set-started-at!` 只写时间戳、不 bump `revision`
（计时文本已单独纳入缓存键）；其余内容型 setter 均会 bump `revision`
以使渲染缓存失效。

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。
