# (gfcode app interactive app-mouse) 模块函数索引

`(gfcode app interactive app-mouse)` 提供应用层鼠标点击与滚轮事件派发处理。

使用时导入：

```scheme
(import (gfcode app interactive app-mouse))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- 把当前选区的屏幕文本复制到剪贴板（OSC 52 + 原生剪贴板）并闪烁 Copied!。
- 返回 #t 表示发生了复制，需要重绘。
- Selecting through the last visible column includes the off-screen
- suffix of a logical table row, not a truncated Markdown cell.
- 处理选区相关的鼠标事件流：
- - press: 记录起始锚点
- - drag: 产生位移时激活选区并更新焦点坐标
- - release: 结束拖拽并固化选区
- - click: 若存在旧选区则清除
- 返回 #t 表示选区状态改变，需重绘
- copy-on-select：松开鼠标即自动复制选区（对齐上游
- tui-alt-screen.ts 的 copyOnSelect，默认开启）。
- macOS 终端拦截 Command 键，Command+C 不会作为任何字节
- 序列上报给程序，因此释放即复制才是主复制路径。
- 派发鼠标事件到 doc 组件树：命中返回 #t，未命中返回 #f
- 检测鼠标事件是否命中“跳到最新消息”提示行热区。
- 若左键按下（press + left）且坐标落在热区内，则触发跳转到底部、
- 清空已有选区并返回 #t；未命中或非左键按下返回 #f。
