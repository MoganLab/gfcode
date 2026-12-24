# (gfcode app interactive selection) 模块函数索引

`(gfcode app interactive selection)` 提供交互模式终端鼠标选区状态模型、坐标正规化、文本提取与 ANSI 高亮包裹。

使用时导入：

```scheme
(import (gfcode app interactive selection))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- 选区坐标归一化：保证 start-coord 在 end-coord 之前（按行优先，同行按列优先）
- 选区反显高亮单行渲染：在 \[c1, c2\] 范围内包裹 SGR 7 (反显) 与 SGR 27 (关闭反显)
- 选区反显高亮多行包裹：首行、中间行、末行切片高亮
- 从单行切片提取纯文本（基于视觉列，向前对齐宽字符，并去除行尾空格）
- 选区纯文本提取：按行列切片、剔除 ANSI、剔除行尾空格、多行 \\n 连接
