# (gfcode app interactive resume) 模块函数索引

`(gfcode app interactive resume)` 提供会话恢复历史加载与会话选择器流程。

使用时导入：

```scheme
(import (gfcode app interactive resume))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- 启动恢复用的会话文件：显式 --session 优先，其次 --continue 取目录最新会话；
- 与 worker 的 setup-session-file 共用同一解析入口，保证前台可见历史与
- 后台落盘目标同源；--no-session 时恒为 #f（不读取也不伪造历史）
- 软件方块光标由搜索框反显绘制，硬件光标保持隐藏
- 不传硬件光标位置：auto-hide 保持隐藏，
- 软件方块光标由搜索框反显绘制
