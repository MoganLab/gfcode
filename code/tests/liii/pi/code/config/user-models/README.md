# (liii pi code config user-models) 测试导览

`(liii pi code config user-models)` 合成内置目录、provider 文件与用户模型文件，
并判断模型是否存在。

## 运行测试

```bash
bin/gf test tools/pi/tests/liii/pi/code/config/user-models/
```

## 测试文件索引

- `pi-user-model-exists-p-test.scm` — 模型存在性判定
- `pi-user-provider-models-test.scm` — provider 可用模型列表
- `pi-user-provider-model-list-test.scm` — 配置视图完整模型列表与 enabled 标记


## 补充说明（源码注释迁移）

- 字段级合并：override 写了的字段生效，其余从 base 取；结果键统一为字符串。headers 是对象级合并：上层提供默认值，下层覆盖同名 header，其他 header 保留；其余模型字段仍按整个字段覆盖。
- 单模型合成：provider 层字段覆盖内置值，模型文件再覆盖其上。合成结果补齐 id 并去掉重复 id 字段（优先保留数据中已声明的 id）。
- 判断模型是否存在于内置目录或模型文件中（ollama 允许本地任意模型）。provider 文件的 `baseUrl`/`api`/`headers` 字段级覆盖内置值（支持 record 或 alist）。
- 白名单模式：按白名单顺序逐个合成；查无此模型时告警忽略（支持字符串 id 或内联模型对象）。全量模式：内置目录逐个套 provider 字段（+ 同名模型文件），再追加目录中不在内置目录里的模型。
- 白名单之外但仍存在于内置目录/模型文件中的模型（配置视图里灰显为不可用）。给模型条目追加可用标记。配置视图用的完整模型列表：可用（白名单内）在前、不可用（被白名单过滤）在后，各带 `"enabled"` 标记。
