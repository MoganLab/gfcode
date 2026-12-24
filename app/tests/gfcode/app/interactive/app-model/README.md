# (gfcode app interactive app-model) 模块函数索引

`(gfcode app interactive app-model)` 提供应用层 /model 模型切换交互流程。

使用时导入：

```scheme
(import (gfcode app interactive app-model))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。

Review 活动（`review-active?`）或 Plan 状态下确认 `/model` 切换模型时，立即清除页脚临时模型覆盖，并发布带 `model_select` 标记的请求选择快照；普通会话保持原行为。

## 补充说明（源码注释迁移）

- 重建模型目录快照（纯函数，供 /config 返回后刷新前台选择器与后台 worker 目录）：
- models: 按 models/providers.json 白名单装配并排序的可用模型列表
- default-model: settings.json 显式指定的 defaultProvider/defaultModel 对；
- 未设置或文件缺失时为 #f（不在选择器上错误标记默认模型）
- /fast 与 /best 是无参数快捷命令：一次回车即切换到对应的 all-in-one 链，
- 不打开模型选择器。目标链未配置时提示用 gf pi config 配置，保持当前模型。
- 精确引用匹配（对齐上游 findExactModelReferenceMatch）：
- provider/id 复合引用或裸 id，大小写不敏感
- 记录模型切换状态到会话文件：前台不知道真实会话路径，
- 投递 session\_state 任务由后台 worker 惰性解析会话文件后落盘；
- 投递失败只提示警告卡片，不回滚已生效的界面状态。
- 会话文件需与上游 pi 双向兼容，因此：
- - 字段名用上游键名 provider / modelId（不写成本仓库内部的 model-id）
- - all-in-one 伪模型一律不落盘：会话条目里只允许出现真实供应商与模型，
- 伪模型仅存在于本次运行的进程内状态，恢复时由 modelIntent 判定
- per-model 覆盖查找（键为 "provider/modelId"）：
- 本实现的 assoc 对字符串键不按 equal? 比较，故自行遍历
- 只更新界面的模型状态（provider/model/supports/可用等级/思考默认级别、
- footer 与编辑器边框）：不持久化默认模型、不写状态条目、不出提示卡片；
- /model 与 /resume 共用，保证显示与实际请求同源
- 目录投影已按显式映射解析；不能因 reasoning 为假而补 off。
- 切模后的等级来自 per-model / 全局默认 / 会话值，不是本次显式覆盖
- 应用模型切换（对齐上游 setModel）：无论 busy/idle 都立即生效。
- - 状态与 footer 的 provider/model/supports 联动
- - thinking 回退到默认级别并按模型能力收敛（不支持 reasoning 时为 off）
- - persist? 时触发 on-save-model 持久化 settings 默认模型
- - 完成后发布一次完整请求选择快照，Worker 在下次请求前应用
- 仅在模型实际变化时记录一次（Ctrl+S 保存同一模型不写）；
- /model 精确引用、选择器确认与保存默认模型都收敛于此出口
- 重建思考能力后发布请求快照；提取为独立入口避免事件分发器超行数限制。
- 登录时保留同一供应商下仍可用的选择，否则取该供应商的首个可用模型。
- 普通刷新只允许在尚未选模时初始化目录模型。
- /fast 与 /best 快捷切换：从模型目录精确匹配 all-in-one/<id>，
- 未配置时提示用 gf pi config 配置，保持当前模型，不打开选择器。
- /model：无参数开选择器；精确引用直接切换；否则回退选择器并预填搜索词
