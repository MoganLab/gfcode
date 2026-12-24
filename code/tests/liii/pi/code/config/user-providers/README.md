# (liii pi code config user-providers) 测试导览

`(liii pi code config user-providers)` 读取 provider 白名单与 provider 层配置文件。

## 运行测试

```bash
bin/gf test tools/pi/tests/liii/pi/code/config/user-providers/
```

## 测试文件索引

- `pi-providers-whitelist-path-test.scm` — 白名单文件路径优先级
- `pi-load-providers-whitelist-test.scm` — 白名单读取与错误处理
- `pi-user-provider-file-test.scm` — provider 文件读取
- `pi-user-normalize-api-test.scm` — api 简写归一化
- `pi-alist-set-key-test.scm` — alist 键替换与追加
- `pi-providers-json-test.scm` — 白名单 JSON 序列化
- `pi-providers-write-writes-test.scm` — 白名单写入计划
- `pi-provider-file-with-models-test.scm` — provider 文件 models 白名单重写


## 补充说明（源码注释迁移）

- 白名单元素校验：非字符串直接抛错。重复 id 检测（保持文件内顺序）。白名单文件路径：`models/providers.json` 优先，回退旧位置 `providers.json`。
- 读取白名单：文件缺失或内容为空数组返回 `#f`（视为未配置，回退全部内置 provider）。语法错（`string->json` 抛 `parse-error`）、元素非字符串、重复 id 均抛错拒启。
- `api` 简写归一化：`anthropic`/`openai`/`google` -> 全名；`responses`/`openai-responses` -> 全名。
- 读 `models/<id>.json` 返回字段 alist，缺失返回 `#f`，语法错告警后返回 `#f`。headers 作为扩展字段保存在 extras 中，统一支持 record 与原始 JSON alist。
- 读 `models/<id>.json` 并解析为 `<pi-provider-entry>`，缺失或解析失败返回 `#f`。就地替换 alist 里的某个键（不存在则追加），保持其余键顺序不变。
- 白名单文本（每行一个 id 的 json array + 换行）。白名单数组重写：保留其它键，`models` 替换为新的 id 列表。
