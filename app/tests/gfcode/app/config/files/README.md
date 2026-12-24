# (gfcode app config files) 测试导览

`(gfcode app config files)` 提供配置 TUI 的只读文件视图、启停计划与
默认模型设置计划。

## 运行测试

```bash
bin/gf test tools/pi/tests/liii/pi/code/modes/config/files/
```

## 测试文件索引

- `pi-config-file-view-test.scm` — provider/模型配置文件只读视图
- `pi-config-plan-toggle-test.scm` — provider/模型启停写入计划
- `pi-config-plan-set-default-test.scm` — 默认模型设置写入计划

## 补充说明（源码注释迁移）

- \---------- 光标定位 ----------
- \---------- 只读文件视图 ----------
- column: 0 = provider 列（看 models/<p>.json），其它 = 模型列（看模型文件）
- \---------- 启停计划 ----------
- 当前可用 provider id（按 state 顺序）
- 该 provider 下可用模型 id（可指定排除项）
- 默认模型的替代者：按 state 顺序找第一个仍可用的 provider/model
- drop-provider? 为真时整条 provider 都被排除（禁用 provider 的场景）
- settings.json 的改动：把默认模型设为 provider/model
- 纯函数：把选中模型设为默认模型（写 settings.json）
- 白名单文本（每行一个 id 的 json array + 换行）
- provider 禁用：从白名单移除，必要时级联默认模型
- provider 启用：加入白名单；缺 <provider>.json 时创建骨架
- provider 启停
- 白名单数组重写：保留其它键的顺序，models 就地替换（原本没有则追加）
- 模型启停（禁用分支）：从白名单移除，必要时级联默认模型
- 模型启停：无白名单 = 新建白名单只含该模型（不存在"删除"语义）
- 纯函数：返回 ((ok . #t/#f) (message . ...) (writes . ((rel . text) ...)))
- column: 0 = provider 列，其它 = 模型列
