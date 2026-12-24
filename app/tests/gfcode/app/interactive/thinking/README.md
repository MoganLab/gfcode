# (gfcode app interactive thinking) 模块函数索引

`(gfcode app interactive thinking)` 提供思维链状态模型、等级轮换与边框颜色辅助。

使用时导入：

```scheme
(import (gfcode app interactive thinking))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- 级别全集与 (liii pi ai thinking) 共用同一来源（对齐上游 EXTENDED\_THINKING\_LEVELS）
- 循环切换到下一个级别；非法输入容错回 "off"
- 各级别的边框/ spinner 颜色（24-bit RGB 前缀，dark 主题实测）：
- off 灰 → minimal 灰蓝 → low 蓝 → medium 长春花蓝 → high 紫 → xhigh 品红 → max 红
