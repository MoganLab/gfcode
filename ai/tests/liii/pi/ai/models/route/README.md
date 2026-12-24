# (liii pi ai models route) 测试导览

`(liii pi ai models route)` 负责 provider 与模型的默认值、可用性判定和路由解析。

## 运行测试

```bash
gf test ai/tests/liii/pi/ai/models/route/
```

## 测试文件索引

- 各供应商默认模型的测试见[默认值测试导览](../defaults/README.md)。
- `pi-provider-has-model-p-test.scm` — `pi-provider-has-model?`：模型目录可用性判定
- `pi-find-model-provider-test.scm` — `pi-find-model-provider`：按模型标识反查 provider
- `pi-route-provider-and-model-test.scm` — `pi-route-provider-and-model`：provider/模型路由与默认值回退
- `pi-ensure-catalog-meta-test.scm` — `pi-ensure-catalog-meta`：模型目录元数据补全

## 路由与目录回退设计说明

- `pi-provider-has-model?`：模型可用性仅以传入的模型目录 `models-store` 为准（内置目录已由上层合并进目录）。**不再回退到内置目录**做可用性判定，否则 `providers.json` / models 白名单对模型可见性的限制会形同虚设。例外：本地 `ollama` 服务的模型由本地动态加载，允许任意模型 id。
- `pi-provider-model-entry`：按目录取模型原始条目（alist，含 `"input"`、`"thinkingLevelMap"` 等原始字段），未命中返回 `#f`；供视觉能力判断等需要目录原始字段的消费方使用（`pi-model-metadata` record 不含这些原始字段）。
- `%catalog-provider-names`：返回目录中出现的 provider 名称列表，保持目录顺序供自动路由使用；目录为空时回退到内置优先级列表。
- `%provider-contains-model?`：判断目录中是否显式包含该模型，不因 `openModels` 配置放宽。
- `pi-find-model-provider` 多候选冲突消解顺序：
  1. `preferred-provider` 非空且出现在候选 `candidates` 中时优先返回；
  2. 无候选（`null?`）返回 `#f`，唯一候选直接返回该候选；
  3. 多个候选时按已知优先级列表 `PI_SUPPORTED_PROVIDERS` 的顺序找第一个命中者，找不到时回退候选列表第一个（`car`）。
- `pi-route-provider-and-model` 的模型校验与默认回退：
  - 若请求模型存在且 `pi-provider-has-model?` 通过，直接返回 `(values provider model-id)`。
  - `is-default-m?` 表示模型既非显式传入也非 provider 环境变量指定（即使用默认模型）：默认模型不在目录内且 `(not (pi-provider-catalog? provider))`（非登录同步目录 provider）时，按上游 `buildFallbackModel` 语义回退到该 provider 在目录中的第一个模型（若有效）；其余不匹配情况抛 provider/model 不匹配错误（`%raise-model-provider-mismatch`）。
  - 同步目录（`pi-provider-catalog?` 为真）只有尚未设置过模型时才允许选目录首项；失效的用户显式选择不能静默替换。
  - 完全未配置模型（`model-id` 为 `#f`）且 provider 目录也为空时，返回 `(values provider "")`：允许未配置模型时仍能启动交互界面，让用户通过 `/login` 登录同步后再选模型。
