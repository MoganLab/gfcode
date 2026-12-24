# (gfcode app interactive app-exit) 模块函数索引

`(gfcode app interactive app-exit)` 提供 `/exit` 退出命令的识别与触发，与快捷键 Ctrl+D 共享统一的退出生命周期。

使用时导入：

```scheme
(import (gfcode app interactive app-exit))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc pi-app-submit-exit!
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- /exit 为无参指令，不接受额外参数：仅严格匹配 "/exit"。
- 带空格的 "/exit foo" 不按退出指令处理，避免误把后续文本当作参数吞掉。
- 触发退出：清空输入框并置位退出标志，由主循环检测后复用与 Ctrl+D
- 完全一致的退出清理路径，跳过消息入队与模型调用流程。
