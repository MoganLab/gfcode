# (gfcode guard config)：JSON 配置与策略快照

本模块读取、校验并合并 Guard 的三层 JSON 配置，输出 `(gfcode guard types)` 定义的 `sh-guard-policy`。它不执行配置中的任何代码，不解析或执行 shell 命令。

## 1\. 配置层级与合并

加载顺序固定为：

1. 内置：`guard/resources/default-policy.json`；
2. 用户全局：`~/.gf/agent/guard.json`，实际目录遵循 `gf-get-config-dir` 的环境覆盖；
3. 项目：`<cwd>/.gf/agent/guard.json`。

每个文件可以是顶层 `rules` 数组形态，也可以是 `ruleSets` 形态。不同层的规则按 `id` 合并：后层同 ID 规则完整替换前层规则，不同 ID 规则追加。单一层内不允许重复 ID。

内置默认 policy 只启用一个 `default` 集合，它通过 rule-id 字符串引用内置规则库：

- `block.edit.outside-workspace` / `block.write.outside-workspace` / `block.bash.outside-workspace`：拦截工作区（cwd）之外的 `edit` / `write` 工具调用与 Bash 重定向写入；
- `allow.edit.tmpdir` / `allow.write.tmpdir` / `allow.bash.tmpdir`：放行系统临时目录内的 `edit` / `write` 与 Bash 重定向写入（`pathPrefix` 为 `@tmpdir`，priority 30 高于写保护的 20）。

内置规则库 `resources/rules/` 另有两条**默认不启用**的规则，供宿主通过临时叠加层（`(gfcode guard overlay)`）按需引用：

- `block.edit.inside-workspace` / `block.write.inside-workspace`：`pathPrefix` 取 `"."` 且不取反，拦截工作区（cwd）之内的 `edit` / `write` 工具调用（code-review 审查会话使用）。

## 2\. ruleSets 形态与 rule-id 引用

```json
{
  "ruleSets": {
    "default": {
      "description": "禁止编辑工作区之外的文件",
      "rules": ["block.edit.outside-workspace"]
    }
  },
  "enabledRuleSets": ["default"]
}
```

- `ruleSets`：`{ <集合名>: { "description": ..., "rules": [...] } }`。
- `enabledRuleSets`：字符串数组，列出要展平的集合名。
- 集合的 `rules` 数组元素可以是：
  - **rule-id 字符串**：到内置规则库 `resources/rules/<id>.json` 读取并加载该 rule。规则库全局共享、不参与三层合并，policy 通过 rule-id 引用。
  - **内联 rule 对象**：直接在该集合内定义一条完整 rule（见第 3 节字段格式）。

引用不存在的 rule-id、引用文件无法解析或校验失败，均视为配置错误（fail-closed，见第 4 节）。

`sh-guard-rules-dir` 返回内置规则库目录，从当前库源码位置定位，不依赖进程 cwd。

## 3\. JSON 规则格式

```json
{
  "id": "block.edit.outside-workspace",
  "effect": "block",
  "priority": 20,
  "tool": "edit",
  "pathPrefix": ".",
  "pathPrefixNegate": true,
  "reason": "禁止编辑工作区之外的文件"
}
```

| 字段               | 必需 | 类型与缺省              | 含义                                                                                                                                                |
| ------------------ | ---- | ----------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------- |
| `id`               | 是   | 非空字符串              | 规则 ID，也是跨层覆盖键。                                                                                                                           |
| `effect`           | 是   | `"allow"` 或 `"block"`  | 命中效果。                                                                                                                                          |
| `command`          | 否   | 非空字符串              | 命令名；缺省或取 `"*"` 表示任意命令。tool 维度的规则（如 `edit` / `write` 写保护）不需要该字段。                                                    |
| `tool`             | 否   | 非空字符串，缺省 `bash` | 规则作用的工具：`bash` / `edit` / `write`。                                                                                                         |
| `pathPrefix`       | 否   | 非空字符串              | 写目标路径前缀，相对 cwd 解析；缺省表示不限制路径。支持 token `@tmpdir`（整段前缀，展开为 `TMPDIR` \> `TEMP` \> `TMP` \> `/tmp`），只在规则侧展开。 |
| `pathPrefixNegate` | 否   | 布尔，缺省 `false`      | 对 `pathPrefix` 取反：`true` 表示写目标不在该前缀内才命中；必须与 `pathPrefix` 同时出现。                                                           |
| `priority`         | 否   | 整数，缺省 `0`          | 决策优先级。                                                                                                                                        |
| `args`             | 否   | 字符串数组              | 出现时要求完整参数逐项相等；省略表示不限制完整参数。                                                                                                |
| `subcommand`       | 否   | 非空字符串              | 首个非选项参数必须等于它。                                                                                                                          |
| `requiredOptions`  | 否   | 字符串数组，缺省空      | 必须全部出现的选项。                                                                                                                                |
| `forbiddenOptions` | 否   | 字符串数组，缺省空      | 出现任一项则该规则不匹配。                                                                                                                          |
| `dynamicArgs`      | 否   | `"allow"` 或 `"block"`  | block 规则缺省 `"block"`，allow 规则缺省 `"allow"`；含动态参数时只有 `"block"` 的规则可匹配。                                                       |
| `reason`           | 否   | 字符串                  | 命中原因；缺省由规则 ID 生成。                                                                                                                      |

JSON 的字符串数组对应 Scheme vector，经校验后转成字符串列表；JSON 布尔解析成符号 `true` / `false`，经校验后转成 Scheme 布尔值。非法类型、缺字段、非法 effect/dynamicArgs、非整数 priority、`pathPrefixNegate` 缺 `pathPrefix`、重复 ID 和 JSON 语法错误均视为配置错误。

`writes` 字段当前仍未实现：写保护暂只覆盖 `edit` / `write` 工具，bash 重定向写不在此列。

## 4\. fail-closed 行为

显式存在但无法读取、解析或校验的配置不会产生静默放行：

- 返回包含配置错误字符串的 `sh-guard-policy`；
- 配置错误状态优先于所有普通规则；
- 后续策略决策和 bash 适配器必须 block；
- 高优先级 allow 不能覆盖配置错误。

不存在的用户或项目配置表示该层为空，不是错误。

## 5\. 导出 API

### `sh-guard-parse-policy`

```scheme
(sh-guard-parse-policy json) ; => sh-guard-policy?
```

接收 `(liii json)` 的 `string->json` 结果，校验并构造无配置错误的 policy。支持顶层 `rules` 数组与 `ruleSets` 形态。输入非法时抛 `sh-guard-config-error`。

### `sh-guard-merge-policies`

```scheme
(sh-guard-merge-policies base override) ; => sh-guard-policy?
```

按规则 ID 将 `override` 合并到 `base`，并保留任一输入中的配置错误。该函数不读文件。

### `sh-guard-load-policy`

```scheme
(sh-guard-load-policy cwd) ; => sh-guard-policy?
(sh-guard-load-policy cwd builtin-path user-path project-path)
```

按内置、用户、项目顺序加载。三个显式路径参数用于隔离测试；缺省时使用第 1 节的标准路径。

### 路径函数

- `sh-guard-default-policy-path`：从当前库源码位置定位内置 JSON，不依赖进程 cwd。
- `sh-guard-rules-dir`：返回内置规则库目录 `<guard-root>/resources/rules`。
- `sh-guard-user-policy-path`：返回 `<gf-get-config-dir>/guard.json`。
- `sh-guard-project-policy-path cwd`：返回 `<cwd>/.gf/agent/guard.json`。

### `sh-guard-load-rule-by-id`

```scheme
(sh-guard-load-rule-by-id rule-id) ; => sh-guard-rule?
```

到内置规则库读取并校验一条规则；rule-id 不存在、文件无法解析或字段非法时抛 `sh-guard-config-error`。ruleSets 的 rule-id 引用与临时叠加层共用该入口。


## 补充说明（源码注释迁移）

- 可选非空字符串字段：字段缺省返回 `#f`（表示"不限制"），显式存在但不是非空字符串则报配置错误，避免把写错的字段静默当成缺省。
- 可选布尔字段：`(liii json)` 把 JSON 布尔解析成符号 `true`/`false`，统一成 Scheme 布尔值。
- `command` 缺省表示"任意命令"，`tool` 缺省为 `bash`。
- rule-id 字符串引用：到内置规则库 `resources/rules/<id>.json` 读文件加载。规则库全局共享、不参与三层合并，policy 通过 rule-id 引用。文件不存在或解析失败抛 `sh-guard-config-error`，沿调用链被 `load-layer` 的 catch 捕获成 fail-closed 的配置错误 policy。
- 配置损坏时的 fail-closed 兜底：`config-error` 字段优先于所有普通规则，受管 bash 调用一律 block，rules 为空仅承载错误信息。
