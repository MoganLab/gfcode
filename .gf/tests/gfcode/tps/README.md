# (gfcode tps) extension 单元测试

验证 `.gf/gfcode/tps.scm` 导出的 `extension` 工厂。

从仓库根目录运行：

```bash
gf test .gf/tests/gfcode/tps
```

- `extension-test.scm` - 扩展加载与行为验证

## 设计说明

TPS 扩展：每次 agent 运行结束时输出一行 token 吞吐量统计。移植自 pi 项目的
`.pi/extensions/tps.ts`（Mario Zechner）：记 `agent_start` 时间戳，
`agent_end` 时计算墙钟耗时；累加所有 assistant 消息的 usage
（input/output/cacheRead/cacheWrite/totalTokens）；输出优先走
`ctx.ui.notify`（TUI 下渲染为聊天区状态行，不进输入区），未 arm notify 时
回退 stderr（verbose / 一次性运行场景）。

输出形如：`TPS 38.5 tok/s. out 414, in 848, cache r/w 15.8K/0, total 17.1K, 10.8s`。

- token 计数采用 human readable 紧凑记法（K=10³, M=10⁶）：
  - `< 1000` 输出整数（如 414、848）；
  - `>= 1000` 用 K/M 后缀保留 1 位小数（如 15808 → 15.8K，2531749 → 2.5M）。
- TPS 保留 1 位小数；耗时（秒）采用时长记法：`29.4s` / `1m30s` / `1h5m`。

内部辅助约定：
- `%start-ms-box`：盒子记录本轮 `agent_start` 的单调毫秒时间戳；多 run 串扰由
  run 入口重置兜底。
- `%->num`：健壮取数，usage 中的值可能是数字或字符串（持久化后），统一转 inexact。
- `%usage-num`：在 usage alist 中按符号/字符串两种键查找并取数。
- `%assistant?`：判定是否 assistant 消息，兼容 record 与 dict（pair）形态。
- `%format-duration`：把 time-delta 格式化为 human readable 时长——
  无 h 无 m 输出 `"29.4s"`（秒保留 1 位小数）；有 m 无 h 输出 `"1m30s"`
  （余秒非零）或 `"12m"`（整分）；有 h 输出 `"1h5m"`（分取整数）。
- `%emit-tps-line`：输出 TPS 行，优先 ctx 携带的 notify（TUI 已 arm），其次
  全局注入点，最后回退 stderr。
