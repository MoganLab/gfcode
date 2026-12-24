# (liii highlight output-rate) 模块函数分类索引

运行时可调速的输出 sink：token bucket 限流，时钟与睡眠可注入，调速不改变文本内容。

## 查看函数文档

```bash
gf doc liii/highlight/output-rate "函数名"
```

## 函数分类索引

- `make-rate-limited-sink` - 构造可调速输出 sink（rate/burst/clock/sleep-fn 可配置）。
- `rate-limited-sink?` - 判断 sink 对象。
- `rate-limited-sink-write!` - 按当前速率分批写出文本。
- `rate-limited-sink-set-rate!` - 运行时动态调速（#f 取消限速）。
- `rate-limited-sink-flush!` - 刷新输出端口。


## 补充说明（源码注释迁移）

- 运行时可调速的输出 sink：token bucket 限流。`rate` 每秒输出的字符单元数（`#f` 不限速）；`burst` 桶容量（瞬时允许输出量）。`clock`/`sleep` 可注入，测试用虚拟时间不实际等待。只控制时间节奏，不改变文本内容、不切断 UTF-8 字符与 ANSI 转义序列。`current-second` 来自 `(liii time)`，系统时钟精度秒级浮点。
- 当前令牌数按经过时间补充，通常封顶 burst；等待大于 burst 的语义单元时允许累加到该单元大小，否则永远无法写出。首次只初始化计时，令牌由构造器或 `set-rate!` 设定不重置。
- 动态调速：新速率立即生效。重置令牌与计时：新 burst 额度立即生效；从有限速率切到 `#f` 立即排空，反向切换重新计额度。
- 若批次末尾落在 CSI/SGR 转义序列中间，扩展到完整序列。Scheme 按字符索引字符串，因此按字符批次写出也不会切断 UTF-8 字符。
- 输出一段文本按当前速率分小批写出，每批之间检查最新速率；写出当前可用一批返回剩余文本。
- 按计费单元等待：`units` 为本次输出的计费数量（字符数或 1 个结构）。按语义单元计费写出：不限速时立即写出，限速时先按 units 等待额度再一次写出整段。
