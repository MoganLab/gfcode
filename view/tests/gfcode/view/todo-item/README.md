# (gfcode view todo-item) 单元测试

定义并测试公共待办展示数据模型 `<todo-item>`。该记录为不可变模型，集中保存编号、标题、状态和可选元数据，不承担状态迁移、批次管理或 Review 解析职责。

从仓库根目录运行：

```bash
gf test view/tests/gfcode/view/todo-item/
```

## 字段与状态

| 字段 | 类型 | 是否可选 | 语义 |
|---|---|---|---|
| `id` | 正整数 | 必填 | 业务层原始编号，不要求连续 |
| `title` | 非空字符串 | 必填 | 紧凑标题，可含中文及空白 |
| `status` | 符号 | 必填 | pending、in-progress、done、skipped、failed、unconfirmed 之一 |
| `severity` | string 或 #f | 可选 | 已格式化的严重程度 |
| `location` | string 或 #f | 可选 | 已格式化的位置，如 `worker.scm:246` |
| `description` | string 或 #f | 可选 | 完整问题描述或补充说明 |

## 模型边界

- 记录不可变，不导出字段修改器；状态更新由业务层创建新记录。
- 构造时严格校验：类型错误抛 `type-error`，空白标题或非法状态抛 `value-error`。
- `todo-current?` 仅判断 `status` 是否为 `in-progress`，不推断自然语言。
- 不提供 `todo-done?`，避免把 `skipped`、`failed` 或 `unconfirmed` 混入成功统计。
- 不序列化记录，不修改 Plan 的现有会话快照格式。
- 不解析 Review finding，也不自动把 `message` 当成 `title`；映射由后续业务层显式完成。

## 函数分类索引

### 构造与谓词
- `make-todo-item` / `todo-item?`
- `todo-current?` - 判断是否进行中

### 访问器
- `todo-item-id` / `todo-item-title` / `todo-item-status`
- `todo-item-severity` / `todo-item-location` / `todo-item-description`
