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

### revision 的原理

`revision` 是单调递增的整数计数器，作为“渲染内容指纹”。这里的
“内容”不是整个 record，而是**参与渲染的输入字段**：`tool-name`、
`args`、`status`、`result`、`expanded?`、diff 四字段，以及经 `timer`
文本体现的计时字段。两个缓存字段（render-cache/card-render-cache）
存的是渲染输出本身，`revision` 则是变更追踪机制，都不算“内容”。

先明确 revision 变与不变各自的意义（注意两个方向不对称）：

- **revision 没变 ⇒ 内容字段没变**（可安全命中缓存）。这是核心
  不变式「内容字段变 ⇒ revision 变」的逆否命题，成立的前提是所有
  会改变渲染输入字段的修改都经过 bump revision 的 setter。若绕过
  setter 直接写字段而不 bump，就会出现“假命中”（渲染残留旧内容），
  这是本方案唯一的正确性风险点。
- **revision 变了 ⇏ 内容一定变，更不保证渲染输出变**（允许假失效）。
  setter 无条件 +1，不检查新值是否等于旧值（写入相同文本也会
  bump），内容改回原样 revision 也不回退；即使字段真变了，可见输出
  也可能不变（如变化落在折叠预览截掉的部分）。假失效的代价只是
  多重渲染一次，安全；假命中才是 bug。设计取向：宁可多渲染，
  不可少渲染。
- 严格地说，不变式只覆盖**经 setter 管理的内容字段**（result、
  expanded?、diff 等；tool-name/args 创建后不变）。不经 setter 的
  渲染影响量（timer/width/主题/异步高亮）不受 revision 追踪，单独
  入键（见下）。完整的命中判定是：
  **revision 没变 且 键中其余小值没变 ⇒ 渲染输出行列表没变**。

**什么是 busy 期间**：指消息队列状态机处于 `'busy` 的时段
（`pi-queue-busy?`，见 `(liii pi agent queue)`）：用户提交消息后，
agent 任务开始执行（出队消费或直投）即转入 busy，直到任务结束或
被 ESC 中止才回到 idle。busy 期间有两套周期性重绘驱动：

- **Working 动画**：输入区上边框的 spinner 按 80ms 节拍推进，但布局
  不变时走轻量路径，只刷新 spinner 那一行，不重渲染历史卡片；
- **bash 计时器**（`pi-app-tool-timer-tick!`）：只要存在运行中的
  bash 工具卡片（编译、测试等长任务），每隔 1000ms 触发一次
  **整帧重渲染**，驱动卡片内 `Elapsed ...` 计时文本按秒推进。

**问题**：整帧重渲染会遍历会话中**所有**工具卡片（含早已完成的历史
卡片）。历史卡片内容未变、本应缓存命中，但若缓存键以
`args`/`result`/`diff-text` 等大字段做 `equal?` 深比较，长会话下每秒
都要逐字符比较所有历史卡片的全文输出，单次命中判定成本 O(全文)，
是主线程 CPU 热点之一（#123）。

**方案**：用 `revision` 把“内容是否变化”的判断从比较内容本身改为
比较一个整数：

1. **写入方约定**：凡会改变渲染输出的修改都必须 bump `revision`，包括
   `tool-card-set-output!`、`tool-card-set-complete!`、
   `tool-card-set-expanded!`、`%tool-card-apply-diff!` 成功应用，以及
   鼠标点击展开。由此维护上述不变式。
2. **读取方约定**：两处渲染缓存的键均用 `revision` 代替内容大字段：
   - bash 原始输出缓存 `render-cache`：键为 `(revision width expanded?)`；
   - 整卡缓存 `card-render-cache`：键为
     `(tool-name revision status width expanded? timer %diff-theme-revision
     highlight-revision highlight-status diff-status)`。
   命中判定只对这些小值做 `equal?`，成本降为 O(小常数)。
3. **不经 setter 的变化单独入键**：不 bump `revision` 但影响渲染的量，
   必须以独立小值纳入缓存键，否则会命中旧渲染：
   - `timer`：bash 每秒变化的 `Elapsed`/`Took` 文本（故
     `tool-card-set-started-at!` 无需 bump）；
   - `width`：终端宽度变化引起的折行/截断；
   - `%diff-theme-revision`：全局主题切换；
   - highlight 视图的 `revision`/`status`：异步语法高亮就绪。

**维护约束**：新增任何会改变渲染输出的字段修改路径时，必须同步
bump `revision` 或将该变化量纳入缓存键，否则破坏「revision 没变 ⇒
内容字段没变」不变式。回归护栏见 `pi-app-render-cpu-test.scm`
（`GF_PI_RENDER_CPU_TEST=1` 启用）。

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。
