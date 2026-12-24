# (gfcode app interactive views wrap) 模块函数索引

`(gfcode app interactive views wrap)` 提供消息卡片正文自动折行与宽度计算辅助组件。

使用时导入：

```scheme
(import (gfcode app interactive views wrap))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- 卡片正文可用宽度：终端宽度减去左右留白，至少保留 1 列
- 折行并逐段生成最终行：
- - text 为卡片正文（可含 \\n，按段落分别折行，空行保留）；
- - left-pad / right-pad 为正文左右留白列数（参与内容宽度计算）；
- - style-fn 接收折行后的每一段，返回该段对应的最终行列表
- （可加前缀、背景色或 ANSI 样式）。
