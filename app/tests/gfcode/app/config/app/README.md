# (gfcode app config app) 模块函数分类索引

`(gfcode app config app)` 提供 `gf pi config` 三列配置 TUI 的主循环与按键处理能力。

使用时导入：

```scheme
(import (gfcode app config app))
```

## 查看函数文档

```bash
gf doc pi-config-run
gf doc pi-config-key-handler
```

## 函数分类索引

### 配置 TUI

- `pi-config-run` - 运行配置 TUI 主循环并返回退出方式
- `pi-config-key-handler` - 处理配置 TUI 的按键，返回新的光标位置与动作

## 补充说明（源码注释迁移）

- 当前光标指向的模型（按 cursor 的 model 下标）
- 返回 (新光标 新激活列 是否退出)；键可为 symbol（特殊键）或字符串（普通字符）
- 退出：仅 q 与 escape
- 纵向移动
- 右侧进入：最多到第三列
- provider 变化时把模型光标夹回有效范围
- 改配置后按 provider id / 模型 id 重新定位光标（默认项会置顶，位置会变）
- nested = #t：由外层 TUI（如 `gf pi` 的 /config）调用，此时不进/退备用屏与
- raw 模式（外层已开启），退出时只清屏并把控制权交回外层。
