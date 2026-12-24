# (liii pi code config thinking) 测试导览

`(liii pi code config thinking)` 按 `models-store` 目录条目查询模型能力：
是否支持 reasoning、可用思考级别集合；目录条目缺失时按上游语义回退到全集。

## 运行测试

```bash
bin/gf test code/tests/liii/pi/code/config/thinking/
```

## 测试文件索引

- `pi-model-supports-thinking-p-test.scm` — reasoning 元数据查询与缺省回退
- `pi-model-available-thinking-levels-test.scm` — 可用思考级别集合与
  reasoning 关闭时的收敛


## 补充说明（源码注释迁移）

- 从 models-store 原始条目查询模型是否支持 reasoning；元数据缺失时默认支持（对齐上游：无模型信息时返回全集级别）。
- JSON 布尔为符号 `true`/`false`，必须归一化后再判真假，否则 `reasoning: false` 会被当成真值。
- 公开包装：`/model` 切换后重算 `supports-thinking`（worker 与 TUI 共用）。目录中没有匹配模型或模型条目时不猜测可用档位。
