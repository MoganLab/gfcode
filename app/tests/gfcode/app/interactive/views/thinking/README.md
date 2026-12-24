# (gfcode app interactive views thinking) 模块函数索引

`(gfcode app interactive views thinking)` 提供思维链（Thinking）卡片组件。

使用时导入：

```scheme
(import (gfcode app interactive views thinking))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- thinking 内容按完整行流式追加；缓存键包含行列表，追加后自然失效。
- hidden 记录 Ctrl+T 折叠态：隐藏时整卡只渲染单行 Thinking... 标签。
- 隐藏态标签：单行斜体灰字 Thinking...（对齐上游 hiddenThinkingLabel）
- 渲染时对每个逻辑行按内容宽度折行（前导空格占 1 列，无背景可填满全宽），
- 避免超宽行被 alt-screen 截断吞掉内容；中文按字符宽度逐字折行。
- 隐藏态只渲染标签行 + 尾部 spacer，hidden 进入缓存键。
- 鼠标左键点击切换思考卡片折叠状态。
- Ctrl+T 切换折叠态：只改 hidden 标志，流式行不受影响；
- hidden 在渲染缓存键中，下次渲染自然按新状态输出
- 组件级谓词：chat 容器中的子项是 component，其 data 才是 <thinking-card> 状态
