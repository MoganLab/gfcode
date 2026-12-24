# (liii pi ai transcript cross-model) 模块函数索引

`(liii pi ai transcript cross-model)` 提供协议无关的跨模型判定与内容块净化（对应上游 pi-ai 的 `api/transform-messages.ts`）：判定历史助手消息是否与当前请求目标同源，并在异构模型下丢弃思维链、剥离工具思考签名与文本块私有签名。仅作用于请求构建链路，不改会话持久化。

使用时导入：

```scheme
(import (liii pi ai transcript cross-model))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc pi-transcript-same-model?
```

## 函数分类索引

### 跨模型判定

- `pi-transcript-same-model?` - 判定历史助手消息是否与当前请求目标属于同一模型

### 内容块净化

- `pi-transcript-normalize-block` - 跨模型时丢弃思维链并剥离私有签名

## 设计说明

- 职责定位：跨模型转录判定与内容块净化（对应上游 pi-ai 的 `api/transform-messages.ts` 中的判定部分）。本库只做协议无关的同模型判定与块级净化，同样**仅作用于请求构建链路，不改会话持久化**。
- `pi-transcript-same-model?`（对标上游 `isSameModel`）：
  - `model` 维度必须完全匹配（目标侧可从 `config` 的 `"model-id"` / `"model"` 字段读取）；
  - `provider` 与 `api`（`provider-api` / `"api"`）属于可选元数据，经内部 `%match-optional` 比对：**两侧都有值时要求严格相等；任一侧缺省时不做额外约束**（缺失 provider/api 元数据的历史消息由 `model` 维度的严格比对兜底）。关联表字段读取兼容字符串键与符号键。
- 内容块净化（`pi-transcript-normalize-block`）：
  - 跨模型时：异构思维链（`thinking` 块）直接丢弃（返回 `#f`），工具调用块的 `thoughtSignature` 与文本块的私有签名字段（如 `signature` / `thoughtSignature` 等）被剥离（同时兼容字符串键与符号键，返回剥离后的新 alist，不修改原块）。
  - 同模型下思维链是否值得保留（内部判断）：含签名（加密推理）或思维正文非空的 thinking 块予以保留；空且无签名的思考块丢弃。
