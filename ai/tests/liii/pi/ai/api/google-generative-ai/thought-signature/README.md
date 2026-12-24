# (liii pi ai api google-generative-ai thought-signature) 模块函数索引

`(liii pi ai api google-generative-ai thought-signature)` 负责 Gemini 3 的
thought signature 回放：校验签名的 base64 合法性，并把 assistant 内容块
（text / thinking / toolCall）转换为 Gemini parts。

跨模型（provider 或 model 不同）时不回传签名，thinking 块被彻底过滤丢弃；针对 Gemini 3+ 对外来无签名 toolCall 的哨兵补齐策略见下文「设计背景与上游方案」。

使用时导入：

```scheme
(import (liii pi ai api google-generative-ai thought-signature))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc gemini-valid-thought-signature?
```

或者指定库名：

```bash
gf doc liii/pi/ai/api/google-generative-ai/thought-signature "gemini-assistant-block->part"
```

## 函数分类索引

### 签名校验
- `gemini-valid-thought-signature?` - 判断 thought signature 是否为合法的 base64（TYPE_BYTES）串

### 内容块转换
- `gemini-assistant-block->part` - 将 assistant 内容块转换为 Gemini part，同模型时回放 thought signature

## 运行测试

```bash
bin/gf test tools/pi/tests/liii/pi/ai/api/google-generative-ai/thought-signature/
```

## 测试文件索引

- `gemini-valid-thought-signature-p-test.scm` — `gemini-valid-thought-signature?`：base64 签名合法性判定
- `gemini-assistant-block-to-part-test.scm` — `gemini-assistant-block->part`：内容块到 part 的转换
- `cross-model-switch-test.scm` — 跨模型切换场景下的思考签名校验与思维链阻断

## 设计背景与上游方案

- 背景：Gemini 3（含 3.x）在开启 thinking 时要求历史 `functionCall` 全部携带 `thoughtSignature`。跨模型切换（例如 all-in-one 链在 Gemini 与 GLM/MiniMax 之间来回切换、回溯历史）会把没有签名的外来 toolCall 原样回放给 Gemini，触发 HTTP 400：`Function call is missing a thought_signature in functionCall parts`。
- 方案：对齐上游 pi 的 `SKIP_THOUGHT_SIGNATURE` 方案（`badlogic/pi-mono` 提交 `a0d839ce8`），为外来无签名的 toolCall 注入官方哨兵值 `GEMINI-SKIP-THOUGHT-SIGNATURE = "skip_thought_signature_validator"` 以跳过签名校验，同时保留工具调用的结构化上下文（不丢失对话事实）。
- 精确边界（不能误伤合法场景）：
  - 只有本来就没有有效 `thoughtSignature` 时才补哨兵；同模型但签名非法（corrupted）时依然剔除（`eff-sig` 为 `#f` 或不写 `thoughtSignature`），因为回传损坏签名同样会报 HTTP 400。
  - 跨模型的外来 toolCall 若本身带有外来模型的签名，也不回传该外来签名，而是走哨兵分支（Gemini 3+ 目标模型下补哨兵）。
  - 同模型的无签名 toolCall（例如流式中断导致签名未收全）在 Gemini 3+ 下同样需要补哨兵，否则照样返回 400。

## 函数细节补充

- `gemini-requires-signature-sentinel?`（内部导出辅助）：判断目标模型是否为 Gemini 3+（主版本号 ≥ 3，解析 `gemini-3*` / `gemini-3.8-flash` / `gemini-live-3*` 等命名中的主版本数字）。外来无签名 toolCall 仅当目标为 Gemini 3+ 时才补哨兵。
- `gemini-valid-thought-signature?`：要求字符串非空、长度为 4 的倍数，字符仅含 `[A-Za-z0-9+/]` 与至多两个末尾 `=`（`=` 只允许出现在最后两位），对齐上游 `isValidThoughtSignature`。
- 签名回放决策（内部 `%resolve-thought-signature`，对齐上游 `resolveThoughtSignature`）：仅当 `same-model?` 为真且签名通过 `gemini-valid-thought-signature?` 时返回原签名；跨模型的签名不回传（异构签名回传报 400 `Corrupted`）。
- `gemini-assistant-block->part` 参数 `same-model?` 为 `#f` 表示外来模型历史；可选参数 `model-id` 为目标模型 id，供内部 `sentinel?` 判断是否满足 Gemini 3+ 补哨兵条件。块类型处理规则：
  - `text`：同模型或跨模型均输出文本 part（跨模型剥离签名；空文本但带有效签名的块保留 part 以回显签名）；空文本且无签名时不产生 part。
  - `thinking`：跨模型时彻底过滤（返回 `#f`），不降级成普通文本，避免把其他模型的思考内容混入当前模型上下文；同模型时保留并附合法签名。
  - `toolCall`：同模型优先附合法原签名，否则按 Gemini 3+ 规则补哨兵；外来 toolCall 一律不附外来签名，在目标为 Gemini 3+ 时补哨兵。
