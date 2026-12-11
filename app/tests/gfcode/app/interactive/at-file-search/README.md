# (gfcode app interactive at-file-search)

`at-file-search` 在指定 cwd 中查找 `at-file` 查询的文件与目录，不负责菜单、调度或写回。候选含 `value`、`directory?`、`label` 和 `description`。

`:cancelled?` 在每次短等待前及两轮扫描之间检查。`:timeout-ms` 是两轮共用的时限（默认 5000 毫秒）。测试可注入 `:tool` 与 `:spawn`：后者接收 argv、cwd、stdout 文件路径并返回控制过程，支持 `wait`（退出码或 `#f`）、`kill`、`reap`、`close`。

```sh
gf test app/tests/liii/pi/app/interactive/at-file-search/
```

假执行器测试始终运行；只有真实 fd 集成测试可因缺少工具跳过。
