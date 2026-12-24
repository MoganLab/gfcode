# (gfcode app interactive views) 模块函数索引

`(gfcode app interactive views)` 提供交互模式消息卡片视图组件集（用户消息卡片、工具卡片等）。

使用时导入：

```scheme
(import (gfcode app interactive views))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- 用户提问卡片：对齐 pi UserMessageComponent，正文 1 空格缩进；
- 超宽行按内容宽度折行（左右各留 1 空格），避免 alt-screen 截断吞掉内容
- 用户卡片：若文本为技能展开块，则以技能折叠卡片呈现（附参独立成卡）
- 排队消息撤回提示行文案（对齐上游 pi interactive-mode dequeueHint）
- 等待队列提示卡片组件 (make-queued-card text)
- 裁剪过长的待发送队列行，保证至少留出 1 行对话区与 3 行输入区，
- 且队列区高度不超过终端高度的 1/3（最多 8 行）
- 重试提示卡片组件 (make-retry-card msg)
- 扩展状态行：对齐上游 ctx.ui.notify -\> showStatus（Spacer(1) + dim 文本）。
- 上方一个空行作间隔，下方为本行 dim 提示，不进输入区。
