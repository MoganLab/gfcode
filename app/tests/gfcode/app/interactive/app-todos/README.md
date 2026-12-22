# (gfcode app interactive app-todos)

统一管理前台完整 Todo 清单的非阻塞回看：从隐藏扩展 Widget `todos-snapshot` 同步结构化快照（普通 alist 列表，便于跨 goroutine 传递），用 `(gfcode view todo)` 的 `todo-full-lines` 渲染全部条目、长标题和描述，并复用只读预览的滚动、翻页、缩放和 `read-only-preview` Esc 隔离。

## 接口

- `pi-app-todos-snapshot app`：把当前快照转换为 `todo-item` 列表；无有效条目返回 `'()`。
- `pi-app-sync-todos-snapshot! app value`：同步非空快照；`#f` 或空列表等同清除。
- `pi-app-clear-todos-snapshot! app`：清除快照；若完整清单详情正处于前台激活状态则一并关闭。
- `pi-app-todos-active? app`：判断当前激活选择器是否为 `/todos` 完整清单。
- `pi-app-open-todos! app`：有有效快照时安装全屏只读预览并返回 `#t`，否则返回 `#f`。
- `pi-app-try-todos! app command args`：命令名为 `todos` / `/todos`、参数为空字符串且有有效快照时打开预览并返回 `#t`；其余返回 `#f` 交由常规扩展命令路径处理（如无快照时的 Plan 原有 `/todos` 通知）。

## 生命周期与交互保证

- 快照 Widget 名通过 `%todos-snapshot-widget-title` 导出；`handle-extension-ui!` 收到该 Widget 时写入快照，不进入可见 Widget 集合。
- 打开预览、Enter/Esc 返回、滚动翻页和终端缩放均在主线程直接完成，不向 `jobs-chan` 发送任务，也不向 `abort-chan` 发送信号；队列保持原 busy 状态。
- `session_resumed` 事件成功后由 `app-resume.scm` 调用清理；`session_resume_error` 不清理。

```bash
gf test app/tests/gfcode/app/interactive/app-todos/
```
