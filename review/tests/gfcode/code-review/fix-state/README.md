# Review Fix 基础状态模型与进度协议

本目录测试 `(gfcode code-review fix-state)`：从带原编号的 Review 问题创建不可变批次状态、解析独立 FIX 进度协议并应用状态迁移。

## 数据结构

模块通过 `define-record-type` 定义三类不可变记录，均不导出修改器：

- `<review-fix-state>`：包含 `items` 字段，为 `<review-fix-entry>` 的有序列表，顺序与创建输入一致。
- `<review-fix-entry>`：包含 `id`（原编号）、`finding`（原始 finding）和 `todo`（当前 `<todo-item>`）。
- `<review-fix-progress>`：包含 `id`（标记中的编号）和 `action`（`start` / `fixed` / `skipped` / `failed` 之一）。

每次状态更新都新建 `<review-fix-state>` 并返回，原状态保持不变。

## finding 映射

创建批次时从 `(原编号 . finding)` 生成初始 `todo-item`：

| 字段 | 来源 |
|---|---|
| `id` | 原编号，不重排、不重编号，支持非连续选择 |
| `title` | `category`；为空白时回退到 `message`，仍空白则使用 `"Code Review"` |
| `status` | 初始为 `pending` |
| `severity` | `CRITICAL` → `Critical`，`HIGH` → `High`，`MEDIUM` → `Medium`，`INFO` → `Info`，其他为 `#f` |
| `location` | 有行号时为 `file:line`，否则为 `file`；文件为空时为 `#f` |
| `description` | 原始 `message`，不截断；空字符串为 `#f`，纯空白字符串原样保留 |

## 进度协议

支持的标记格式（全大写动作、正整数编号）：

```text
[FIX:3:START]
[FIX:3:FIXED]
[FIX:3:SKIPPED]
[FIX:3:FAILED]
```

- 不使用 `[FIX-DONE:3]`，避免与 Plan 的完成协议混淆。
- 解析器只处理传入的一段文本，不读取消息历史、思考块或工具结果；消息来源过滤由后续接入层负责。
- 非法编号（0、负数、小数）、小写动作、未知动作、多余字段及 `[FIX-DONE:n]`、`[DONE:n]` 均被忽略。
- 自然语言（如“全部完成”）不会推断为修复成功。

## 状态迁移规则

- `START`：目标为 `pending` 或 `in-progress` 时变为 `in-progress`，同时将其他 `in-progress` 项退回 `pending`；目标已为终态时忽略。
- `FIXED` / `SKIPPED` / `FAILED`：直接将目标置为 `done` / `skipped` / `failed`，不要求先出现 `START`。
- 同一文本中多个标记按出现顺序依次应用，后一个明确终态覆盖前一个终态。
- 重复标记幂等；未知编号不改变状态。

## 进度统计与结算

- `review-fix-state-total` 返回条目总数。
- `review-fix-state-fixed-count` 只统计 `done`；`skipped`、`failed`、`unconfirmed` 均不计入修复成功。
- `review-fix-state-finish` 与 `review-fix-state-abort` 执行相同的结算规则：把 `pending` 和 `in-progress` 转为 `unconfirmed`，保留已有的 `done`、`skipped`、`failed`。两者幂等，不执行 UI 或清理副作用。

## 边界

本模块只负责基础数据模型和协议解析，不生成 Widget 或 Status 更新，不修改修复提示词，也不接入手动或自动 Review 流程。

从仓库根目录运行测试：

```bash
gf test review/tests/gfcode/code-review/fix-state/
```
