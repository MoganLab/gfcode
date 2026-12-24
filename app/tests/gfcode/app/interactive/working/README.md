# (gfcode app interactive working) 模块函数索引

`(gfcode app interactive working)` 提供交互式界面工作状态动画指示器（working indicator）。

使用时导入：

```scheme
(import (gfcode app interactive working))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- 盲文点阵帧序列与动画节拍，与 pi 的 Loader 默认值一致
- pi 的 thinking 边框紫色（tmux 实测 RGB 151,118,229）；
- 现由调用方按当前 thinking level 注入颜色，与编辑器边框保持一致
- Working 指示器状态：
- frame-index: 当前帧下标（0..9）
- last-tick:   上次动画节拍的单调毫秒时间戳，#f 表示尚未开始
- 推进到下一帧，循环滚动
- 复位到初始帧与未开始状态（idle 时调用，下次 busy 从 ⠋ 重新开始）
- 渲染嵌入编辑器上边框的 Working 行：
- "── ⠋ Working " 前缀 + 横线填满整行，统一用 color 包裹
