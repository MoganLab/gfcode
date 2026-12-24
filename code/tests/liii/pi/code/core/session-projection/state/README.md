# (liii pi code core session-projection state) 模块函数分类索引

`(liii pi code core session-projection state)` 提供会话投影状态的汇总能力。

使用时导入：

```scheme
(import (liii pi code core session-projection state))
```

## 查看函数文档

```bash
gf doc pi-collect-projection-state
```

## 函数分类索引

### 状态汇总
- `pi-collect-projection-state` - 汇总会话投影中的思考级别与模型来源状态（模型来源带 `modelSource` 标记：`model_change` 为用户显式切换，`assistant` 为上一轮实际服务的物理节点）


## 补充说明（源码注释迁移）

- 字段访问兼容字符串键与符号键；与投影主库的 `%ref` 同构（子库不共享内部定义）。条目 id 仅接受非空字符串其余按缺失处理。路径上最后一个指定 type 的条目（根到叶顺序中最靠近叶子）无匹配返回 `#f`。
- 状态字段的字符串值按 keys 顺序取第一个字符串值。上游会话条目的键是 `"thinkingLevel"` / `"modelId"`，本仓库描述读写时使用 `"level"` / `"model-id"`；此处兼容读取上游会话与本地写入的两种拼写，优先上游键名。值缺失或非字符串时继续尝试后一个键，全部不可用返回 `#f`。
- 模型状态的最后一条来源：model_change 或 assistant 消息（对齐上游 `getSessionContextSettings`：两者都参与模型状态，后者在路径上更靠后时覆盖前者）。模型来源条目的类型：model_change（用户显式切换模型）或 assistant（assistant 消息里记录的实际服务节点）。两者都能提供 provider/model 但语义不同：前者是用户意图，后者只是上一次请求实际落在哪个物理节点上。
- 用户模型意图：路径上最后一条 model_change 条目的模型。all-in-one 会话的 assistant 消息记的是实际服务节点不是用户选择的模型，因此只有在 model_change 里才能看到用户真正选过的模型（包括伪模型）。模型意图条目里的 provider/modelId（model_change 条目自带这两个字段）。模型来源条目的字段：model_change 自带 provider/modelId，assistant 消息把 provider/model 放在 message 里，缺失返回 `#f`。
- `pi-collect-projection-state` 从完整路径提取会话设置（对齐上游 `buildSessionContext` 的第二步）：thinking_level_change 取思考等级；model 取路径上最后的模型来源（model_change 的 provider/modelId 或更靠后的 assistant 消息的 provider/model）；modelSource 标明模型来源类型（model_change 用户显式切换或 assistant 实际服务节点）供会话状态合并时区分"用户意图"与"上一轮实际落点"；modelIntent 为用户模型意图（路径上最后一条 model_change 条目的模型，`#f` 表示从没切过）。同类条目多次出现时路径上最后一条（最靠近叶子）为准。值缺失或非字符串时该字段按缺失处理不产出字段也不记来源 id。provider/modelId 任一可用即产出 model 子 alist，只放入可用键。
- 返回 `#f`（路径上没有可用的状态条目，沿用命令行与配置文件）或 alist：thinkingLevel/thinkingLevelEntryId/model（provider/modelId）/modelEntryId/modelSource/modelIntent，来源 id 为该字段实际取值的那条状态条目的 id。
