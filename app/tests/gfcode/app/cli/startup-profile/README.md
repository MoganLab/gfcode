# (gfcode app cli startup-profile) 测试导览

`(gfcode app cli startup-profile)` 提供 TUI 启动性能剖析：仅在环境变量
`PI_STARTUP_TIME` 开启时在 TUI 显示阶段耗时；仅 `PI_STARTUP_PROFILE` 开启时写入
`~/.gf/agent/logs/pi-startup-YYYY-MM-DD.log`，两个开关默认关闭。

## 运行测试

```bash
gf test app/tests/liii/pi/app/cli/startup-profile/
```

## 测试文件索引

- `pi-startup-profile-p-test.scm` — `pi-startup-profile?`：剖析开关判定
- `pi-startup-phase-test.scm` — `pi-startup-phase`：阶段计时器（返回值与异常传播）
- `pi-startup-timer-test.scm` — `pi-startup-timer`：剖析首帧计时
- `with-pi-startup-report-test.scm` — `with-pi-startup-report`：TUI 显示开关
