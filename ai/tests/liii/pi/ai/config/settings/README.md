# (liii pi ai config settings)

客户端全局偏好配置 `<pi-settings>` 记录与序列化原语。

## 测试命令

```bash
bin/gf test library/tests/liii/pi/ai/config/settings/
```

## 函数分类

- `pi-settings` - 构造带默认值与关键字参数的 `<pi-settings>` 记录
- `pi-settings?` - 判断对象是否为 `<pi-settings>` 记录
- `pi-settings-default-provider` - 获取默认服务商名称
- `pi-settings-default-model` - 获取默认模型标识符
- `pi-settings-default-thinking-level` - 获取默认思考级别
- `pi-settings-http-proxy` - 获取 HTTP 代理地址
- `pi-settings-retry` - 获取重试策略配置
- `pi-settings-default-tools` - 获取默认启用的工具列表
- `pi-settings-session-dir` - 获取会话数据保存目录
- `pi-settings-hide-thinking-block` - 获取是否隐藏思考内容块
- `pi-settings-model-thinking-levels` - 获取按模型覆盖的思考级别关联表
- `pi-settings-enable-skill-commands` - 获取 Agent Skills 命令开关
- `pi-settings-model-thinking-level` - 查询指定服务商与模型的思考级别
- `pi-settings->json` - 将 `<pi-settings>` 转为 JSON 关联列表
- `json->pi-settings` - 从 JSON 关联列表解析 `<pi-settings>`

## 工具执行模式与 per-model 思考覆盖

- `pi-settings-tool-execution`：读取工具批次执行模式（`parallel` 默认或 `sequential`），仅接受符号 `'parallel` / `'sequential` 或对应字符串 `"parallel"` / `"sequential"`，其他非法取值一律回退默认 `'parallel`，避免配置笔误静默改变执行语义。
- per-model 思考级别覆盖：`pi-settings-model-thinking-level` 查询键为 `"provider/modelId"` 格式的映射表（对齐上游 `modelThinkingLevels` 配置项）。由于本实现的 `assoc` 对字符串键不按 `equal?` 比较，内部自行遍历 alist 做字符串相等匹配。
