# (gfcode app interactive at-file-search)

`at-file-search` 在指定 cwd 中查找 `at-file` 查询的文件与目录，不负责菜单、调度或写回。候选含 `value`、`directory?`、`label` 和 `description`。

`:cancelled?` 在每次短等待前及两轮扫描之间检查。`:timeout-ms` 是两轮共用的时限（默认 5000 毫秒）。测试可注入 `:tool` 与 `:spawn`：后者接收 argv、cwd、stdout 文件路径并返回控制过程，支持 `wait`（退出码或 `#f`）、`kill`、`reap`、`close`。

```sh
gf test app/tests/liii/pi/app/interactive/at-file-search/
```

假执行器测试始终运行；只有真实 fd 集成测试可因缺少工具跳过。

## 补充说明（源码注释迁移）

- 子进程直接写私有临时文件，避免等待子进程时 stdout 管道写满，且保留 NUL 字节。
- Decode individual NUL records: a non-UTF-8 filename must not discard its neighbours.
- 排名键只计算一次；显示前缀只用于展示和写回，不参与命中判定。
