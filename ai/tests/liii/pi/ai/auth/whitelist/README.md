# (liii pi ai auth whitelist) 模块函数索引

`(liii pi ai auth whitelist)` 提供 models/providers.json 白名单的读、写、合并原语（对齐 pi Models 的 completeProviderAuthentication：登录后把 provider 合并进白名单，使 /model 与 --list-models 即时可见）。保持 ai 层纯净，仅用 ai 层 + 标准库原语实现，不反向 import code 层（避免循环依赖）。

使用时导入：

```scheme
(import (liii pi ai auth whitelist))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc pi-auth-save-provider-whitelist!
```

## 函数分类索引

### 内置集合与合并

- `pi-auth-builtin-provider-ids` - 内置 provider id 全集（白名单回退基线，排除 all-in-one）
  - 取 `PI_SUPPORTED_PROVIDERS` 按 `string<?` 排序后的列表；`all-in-one` 为伪 provider 不计入登录写入（其可见性由子 provider 是否激活决定），故不在 `PI_SUPPORTED_PROVIDERS` 中。白名单缺失或为空时，全部内置 provider 视为已配置（对齐 `%provider-ids` 回退语义）。
- `pi-auth-merge-provider-id` - 不重复追加 provider id 到白名单列表
  - 保持既有顺序，已存在则原样返回 `ids`。

### 读写原语

- `pi-auth-read-provider-whitelist` - 读取 models/providers.json 白名单（兼容顶层 providers.json）
  - 文件缺失、非数组或空数组返回 `#f`（视为未配置，回退内置全集）；优先读 `models/providers.json`，不存在时回退读顶层 `providers.json`。
  - 语法错（`string->json` 抛出）、顶层非数组（`value-error`）、元素非字符串（`type-error`）、重复 id（`value-error`）均抛错（与 `pi-load-providers-whitelist` 一致），由调用方 `catch` 决定是否中止写入，避免静默覆盖用户手写的异常白名单。
- `pi-auth-write-provider-whitelist!` - 原子写 models/providers.json 白名单（tmp + rename）
  - 复用 `auth.json` 同样的原子写策略（`.tmp` 写入后先删旧文件再 `rename`），自动递归创建 `models` 父目录，保证落盘过程不被读到半截 JSON。
- `pi-auth-save-provider-whitelist!` - 合并 provider 进白名单（读现状→追加→原子落盘，失败静默）
  - 读取现状时若文件缺失回退到 `pi-auth-builtin-provider-ids`；失败静默忽略（白名单缺失只影响 `/model` 与 `--list-models` 可见性，不应使登录失败）。
