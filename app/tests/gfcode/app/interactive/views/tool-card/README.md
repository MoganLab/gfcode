# (gfcode app interactive views tool-card) 模块函数索引

`(gfcode app interactive views tool-card)` 提供工具调用卡片组件（工具名、参数、状态、输出与展开状态）。

使用时导入：

```scheme
(import (gfcode app interactive views tool-card))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- 工具调用卡片的可变状态。pending 卡片在 start/update/end 事件间复用。
- 原始 bash 输出缓存与完整卡片渲染缓存分别保存，避免互相覆盖。
- \#f requests deferred application; terminal failures and duplicate results
- are ignored rather than replacing the body of an already-finished card.
- 与上游每秒刷新一致：Working 动画可更频繁重绘，但时间只按秒推进
- 状态仅由背景表达（对齐 pi Box bgFn）：pending 灰蓝 / success 绿 / error 红；
- 前景不随状态染色（标题 toolTitle、输出 muted）
- 对齐上游 VisualLinePreview：按 (result width expanded?) 缓存渲染行。
- 转录中每个结果每帧都会渲染，不缓存时大输出会使 CPU 飕升
- 着色分段 → ANSI 文本：bold=toolTitle 粗体 / accent / muted / warning
- 对齐上游 theme.fg：每段末尾只选择性重置（粗体 22+39，其余 39），
- 绝不发 \\x1b\[0m 全重置，否则会清掉行首 apply-card-bg 设置的卡片背景色
- Bash 使用上游专用渲染：无状态徽标，输出与计时前后各一个空行；
- 命令标题用 toolTitle（亮色加粗），超时提示用 muted（不加粗），
- 输出/计时用 toolOutput（muted）；
- 对齐 pi Box(paddingX=1, paddingY=1)：上下各一行背景空行包住命令与输出
- 先按分段着色再折行：wrap-text 是 ANSI 感知的，行尾只发选择性复位
- （\\x1b\[39m/\\x1b\[22m 等），不会用 \\x1b\[0m 全重置清掉卡片背景色，
- 超宽折行也能保持命令粗体标题色与超时提示 muted 的分段样式
- 各工具折叠预览行数，对齐上游 renderers/\*.ts：
- read=0（折叠态不显示输出，仅标题行；错误时例外，见下）、write/edit=10、
- grep=15、find/ls=20，未知工具兑底=10；bash 走专用渲染不经过此表
- 渲染工具卡片多行行列表的辅助函数（非 bash 工具）
- 对齐 pi ToolExecutionComponent 的 Box(paddingX=1, paddingY=1)：
- 无状态徽标；标题 = 粗体工具名 + accent 路径；输出 = muted、缩进 1；
- 上下各一行背景空行；pending/绿/红背景把命令与输出整个包住；
- 标题先分段着色再折行，超宽时保持分段样式（issue #1484）；
- 展开态不受预览行数限制，折叠态按工具取预览行数（Ctrl+O 全局切换）
- 超宽输出按内容宽度折行（左右各留 1 列），
- 避免 alt-screen 截断吞掉错误详情；折叠态的
- max-lines 限制作用于逻辑行，折行发生在渲染层
- bash pending 卡片将按秒变化的计时文本纳入键，其余字段
- 覆盖状态、流式输出与展开切换，命中时不会残留旧内容。
- 点击展开响应判断：已完成工具（success/error）或运行中带 Elapse 提示的 bash 工具
- 工具调用状态卡片组件 (make-tool-card tool-name args status \[result\])
- status: 'pending / 'success / 'error
- 点击切换展开（对齐上游 createResultRegion）：
- click + 左键 + 工具已完成或运行中带 Elapse 提示时翻转；其余 pending 不响应
