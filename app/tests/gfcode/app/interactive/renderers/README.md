# (gfcode app interactive renderers) 模块函数索引

`(gfcode app interactive renderers)` 提供工具调用参数与结果格式化渲染器。

使用时导入：

```scheme
(import (gfcode app interactive renderers))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- 格式化单个键值对
- 格式化未知工具参数为简短 key=value
- 着色分段：角色与文本的 alist，角色为 symbol：
- bold=toolTitle 粗体 / accent=路径或模式 / muted=次要信息 / warning=范围
- 对齐上游各 renderCall 渲染器（bash.ts/read.ts/grep.ts 等）的着色结构。
- bash 格式化：整段 "\$ cmd" 粗体，超时后缀 muted
- read 范围后缀计算（对齐上游 formatReadLineRange：":起-止" / ":起"）
- read 格式化：粗体名 + accent 路径 + warning 范围
- 单文件操作工具（write/edit）格式化：粗体名 + accent 路径
- 模式查找工具（grep/find）格式化：粗体名 + accent 模式 + muted " in 路径"
- 对齐上游：grep 模式包裹为 /pattern/，find 模式原样；路径缺省为 "."
- ls 格式化：粗体名 + accent 路径
- web\_search 格式化：粗体名 + accent 查询串
- 未知工具兜底：粗体名 + muted 参数预览（对齐上游 formatToolCallWithArgs）
- 查找已注册工具定义：供 question 等插件工具经 render-call/render-result
- 渲染调用标题与结果摘要。
- 各内置工具的着色分段 (format-tool-call-segments name args)
- 格式化工具调用命令行第一行的纯文本 (format-tool-call name args)
- 即着色分段的文本拼接，供无色场景与降级换行使用
- 时长格式与上游 formatToolDuration 一致。
- Bash 输出折叠预览行数（对齐上游 BASH\_PREVIEW\_LINES = 5）
- 折叠态尾部处理：只 wrap 最后 %bash-preview-lines 个逻辑行，
- 取最后 %bash-preview-lines 个视觉行（每个逻辑行至少占 1 视觉行，
- 因此最后 N 个视觉行必然来自最后 N 个逻辑行）。
- 大输出每帧全文 wrap 会使 CPU 飙升，故折叠态绝不处理全文。
- 注：hidden 计数为逻辑行数（上游为视觉行数，因其 wrap 为 C 实现；
- 两者仅在超宽行 wrap 场景有差异，展示效果等价）
- 显示的逻辑行数：尾部全部显示，或被截到前 %bash-preview-lines 个逻辑行
- Bash：展开态全文 wrap，折叠态仅尾部处理
- 截断折叠辅助
- 格式化工具结果行并折叠
- (format-tool-result-lines name result :max-lines 5 :expanded? #f)
- 对齐上游各工具 renderResult：expanded? 为 #t 时全文输出（无截断提示）；
- 否则按 max-lines 折叠，max-lines 为 0 时折叠态不显示任何输出行
