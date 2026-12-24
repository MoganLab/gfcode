# (liii pi ai thinking) 模块函数索引

`(liii pi ai thinking)` 提供思考级别（thinking level）的定义、模型能力判断、级别收敛以及生效级别优先级解析。

使用时导入：

```scheme
(import (liii pi ai thinking))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc pi-resolve-thinking-level
```

## 函数分类索引

### 思考级别定义

- `pi-thinking-levels` - 思考级别全集列表
- `pi-default-thinking-level` - 默认思考级别
- `pi-thinking-level?` - 判断是否为合法的思考级别

### 模型能力判断

- `pi-json-true?` - 判断 JSON 布尔真值
- `pi-model-supports-reasoning?` - 判断模型是否支持推理
- `pi-model-thinking-levels` - 获取模型支持的思考级别集合

### 级别收敛与解析

- `pi-request-thinking-params` - 从请求对应的模型条目读取目标档位与 `compat.thinkingFormat`
- `pi-request-thinking-target` - 仅返回请求目标档位
- `pi-clamp-thinking-level` - 收敛思考级别至可用级别集合
- `pi-resolve-thinking-level` - 按优先级解析最终生效的思考级别

## 设计说明

- 模块职责：思考级别（thinking level）纯函数层，对应上游常量与函数映射：
  - `pi-thinking-levels`：级别全集（对齐上游 `EXTENDED_THINKING_LEVELS`），从弱到强为 `off` → `minimal` → `low` → `medium` → `high` → `xhigh` → `max`。
  - `pi-default-thinking-level`：用户未显式指定时的默认兜底值 `"medium"`（对齐上游 `DEFAULT_THINKING_LEVEL`）。
  - `pi-thinking-level?`：判断字符串是否属于上述全集。
  - `pi-model-thinking-levels`：按模型能力得出可用级别集 —— 若模型没有声明 `thinkingLevelMap` 映射，reasoning 模型默认接受全部档位；映射一旦声明则只接受其中非 null 映射的档位。
  - `pi-clamp-thinking-level`：把请求级别收敛到最近的支持级别（对齐上游 `clampThinkingLevel`）：先向更高档扫描，找不到再向更低档扫描；请求级别不在全集内时取可用集首项；可用集为空时回退 `"off"`。
  - `pi-resolve-thinking-level`：按「CLI 显式值 \> per-model 覆盖（`"provider/modelId"`）\> 全局默认 \> 默认级别 `"medium"`」解析生效级别（对齐上游 `getDefaultThinkingLevel` / `getModelThinkingLevel` 优先级），最后按模型可用级别集收敛。
- JSON 布尔归一（`pi-json-true?`）：`string->json` 解析出的 JSON 布尔是符号 `'true`/`'false`（不是 `#t`/`#f`），而内置模型目录里直接写的是 `#t`/`#f`，两者都要正确判定，否则 `reasoning: false` 会被当成真值。
- 模型是否支持 reasoning（`pi-model-supports-reasoning?`）的边界语义：
  - 模型条目缺失（元数据不可得）时按「支持」处理，返回全集级别（沿用原 `tools/pi` 语义：无模型信息时不限制级别）；
  - 条目存在但无 `reasoning` 字段时按「不支持」处理；
  - `reasoning` 字段为 JSON 布尔时需先经 `pi-json-true?` 归一化再判真假。
- 其他内部约定：
  - alist 取值辅助（`%entry-ref` 及 `settings.scm` 中类似的按键遍历）：兼容字符串键与符号键；由于本环境中 `assoc` 对字符串键不按 `equal?` 比较（`string?` 键查找不可靠），必须自行遍历比对而不能直接依赖 `assoc`。
  - 非空字符串判定：空串与纯空白串都视为未设置。
  - `pi-request-thinking-target` / `pi-request-thinking-params`：从同一条模型条目同时解析档位目标与请求格式（如 `thinkingFormat`），避免协议层再次查询模型目录。
