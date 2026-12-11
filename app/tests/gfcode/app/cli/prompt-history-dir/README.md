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
