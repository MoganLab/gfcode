# (gfcode app interactive views assistant) 模块函数索引

`(gfcode app interactive views assistant)` 提供助手（Assistant）消息卡片组件。

使用时导入：

```scheme
(import (gfcode app interactive views assistant))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- 助手正文透明无背景、无前缀符号；
- 超宽行按内容宽度折行（右侧留 1 列边界），避免 alt-screen 截断吞掉内容；
- 末尾保留一行空行作为卡片间隔
- Preserve the worker's styled prefix until the replacement arrives. Only
- the last logical row can join the delta; wrap the joined row once.
