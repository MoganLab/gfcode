# (gfcode app interactive worker) 模块函数索引

`(gfcode app interactive worker)` 提供交互式模式后台 Worker，负责异步驱动 Agent 会话主循环并投递事件。

使用时导入：

```scheme
(import (gfcode app interactive worker))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 异常出口的扩展清理事件

`pi-tui-run-worker` 的回合异常出口（如 Provider 直接抛错，可能没有正常 `agent_end`）会通过运行期扩展事件桥发送一次 `review_fix_clear`，供 Review 扩展按当前会话清理修复 Todo。

- 不伪造正常 `agent_end`，不改变原有错误日志、`error` 卡片及随后的 `agent_settled #f` 时序。
- 清理事件及其监听器异常不会掩盖原始 Provider 异常。
- 正常完成时不发送 `review_fix_clear`。
