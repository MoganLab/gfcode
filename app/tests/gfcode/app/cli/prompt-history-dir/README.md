# (gfcode app cli prompt-history-dir) 测试导览

`(gfcode app cli prompt-history-dir)` 负责 TUI 跨会话 prompt 历史的来源目录解析：
与 worker 落盘共用 `resolve-session-dir`，`--no-session` / `--no-prompt-history`
时不读盘。

## 运行测试

```bash
gf test app/tests/liii/pi/app/cli/prompt-history-dir/
```

## 测试文件索引

- `pi-prompt-history-session-dir-test.scm` — `pi-prompt-history-session-dir`：跨会话历史来源目录解析

## 补充说明（源码注释迁移）

- \--session-dir / PI\_CODING\_AGENT\_SESSION\_DIR / settings.sessionDir 覆盖
- 都随 resolve-session-dir 自动生效；--no-session 与 --no-prompt-history
- 时返回 #f（交互层据此不读盘，Arrow Up 与关闭前完全一致）。
- 配置解析失败降级为 #f：TUI 照常启动，只是没有跨会话历史。
