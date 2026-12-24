# (liii pi code config user-catalog) 测试导览

`(liii pi code config user-catalog)` 装配用户 provider/模型目录，并处理默认模型的
自动激活。

## 运行测试

```bash
bin/gf test tools/pi/tests/liii/pi/code/config/user-catalog/
```

## 测试文件索引

- `pi-build-user-catalog-test.scm` — 白名单驱动的用户目录装配、白名单与路径读取
- `pi-build-config-catalog-test.scm` — 配置浏览视图（启用/禁用 provider）
- `pi-user-provider-config-test.scm` — 从目录取 provider 层配置
- `pi-resolve-default-target-test.scm` — 默认 provider/model 解析与斜杠语法
- `pi-auto-activate-default-model-bang-test.scm` — 默认模型自动激活写盘


## 补充说明（源码注释迁移）

- 白名单加载由 `(liii pi code config user-providers)` 提供，此处再导出保持入口单一。
- provider 名（内置注册表优先，缺失时用 id 本身）。provider 层 `baseUrl`/`api`：用户文件优先，回退内置注册表；`api` 归一化为全名。
- 单个 provider 的目录条目（models 取可用模型；配置视图另用 `%config-entry`）。provider id 列表：普通 provider 由白名单控制；all-in-one 不依赖白名单，配置有效时默认追加（兼容旧白名单中已显式包含 all-in-one 的配置）。
- 配置浏览视图：全部内置 provider（白名单顺序在前）+ 每个 provider 的全部模型，各自带 `"enabled"` 标记，供 `gf pi config` 区分可用/不可用。白名单外的内置 provider（按 id 排序）用于配置视图灰显。
- 构造用户 catalog（provider 集与顺序由白名单决定）。从 catalog 取 provider 层配置，无则 `#f`。解析 settings 中的默认 provider 与 model（支持 `provider/model` 斜杠语法）。
- 自动激活检测与写盘：若默认 provider/model 处于未激活状态，且该模型在内置目录或模型文件中真实存在，将其追加进对应白名单（原子落盘并保持文件其余键及顺序不变）。返回 `#t` 表示执行了写入，`#f` 表示无需激活或无法激活。
