# (liii pi app cli startup-profile) 测试导览

`(liii pi app cli startup-profile)` 提供 TUI 启动性能剖析：仅在环境变量
`PI_STARTUP_PROFILE` 开启时按阶段计时并落盘到
`~/.gf/agent/logs/pi-startup-YYYY-MM-DD.log`，默认关闭、零开销。

## 运行测试

```bash
gf test app/tests/liii/pi/app/cli/startup-profile/
```

## 测试文件索引

- `pi-startup-profile-p-test.scm` — `pi-startup-profile?`：剖析开关判定
- `pi-startup-phase-test.scm` — `pi-startup-phase`：阶段计时器（返回值与异常传播）
