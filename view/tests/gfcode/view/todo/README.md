# (gfcode view todo) 单元测试

测试公共 Todo 展示组件 `(gfcode view todo)`，提供紧凑清单与完整清单两种纯函数渲染入口。组件只依赖 `(gfcode view todo-item)` 和通用显示宽度库，不依赖 App、Plan 或 Review。

从仓库根目录运行：

```bash
gf test view/tests/gfcode/view/todo/
```

## 渲染入口

### 紧凑清单
- `todo-compact-lines items width [max-lines]`：每项一行，长列表折叠。
- 默认 `max-lines` 为 6，对应最多 5 个待办加 1 行折叠提示。
- 折叠窗口围绕首个 `in-progress` 项居中；无进行中项时以首个 `pending` 项定位，但不把它标记为进行中。
- 折叠时追加 `... 还有 N 项 · /todos 查看全部`，N 为未展示的待办总数。
- 高度为 1 且需折叠时只保留定位到的一个待办，不用提示挤掉任务。

### 完整清单
- `todo-full-lines items width`：保留全部条目与详情，不折叠数量。
- 有 `description` 的条目在标题行下追加缩进详情；长标题和详情按宽度折行，不截断。
- 不产生折叠提示，滚动与翻页由后续 PR 5 接入。

## 状态样式

| 状态 | 符号 | 样式 |
|---|---|---|
| `pending` | `☐` | 普通文本 |
| `in-progress` | `▶` | 强调色、加粗 |
| `done` | `☑` | 绿色、删除线、弱化 |
| `skipped` | `−` | 弱化文本 |
| `failed` | `✗` | 错误色 |
| `unconfirmed` | `?` | 弱化文本 |

原始编号、标题和顺序原样保留，不重新编号、不排序、不推断状态。每行 `display-width` 不超过 `width`，不强行补齐到宽度。
