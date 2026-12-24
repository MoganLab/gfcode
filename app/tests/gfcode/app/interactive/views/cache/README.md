# (gfcode app interactive views cache) 模块函数索引

`(gfcode app interactive views cache)` 提供组件渲染行缓存抽象，用于加速不变卡片的二次渲染。

使用时导入：

```scheme
(import (gfcode app interactive views cache))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- 相同键直接返回上次行列表，避免历史卡片逐帧重算。
