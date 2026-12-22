# (gfcode guard types)：核心数据模型

本模块定义 Guard 的四类核心记录：`sh-guard-policy`、`sh-guard-rule`、`sh-guard-violation` 和 `sh-guard-decision`。它们分别表示“当前策略”“一条规则”“一次规则命中”和“一次检查的最终决策”。

这些记录只承载数据，不读取文件、不解析 shell、不执行命令，也不调用扩展宿主。配置模块负责从 JSON 构造 policy/rule，遍历器负责提取命令调用，策略模块负责产生 violation/decision，适配器负责把 decision 转成扩展事件。

## 1\. 一次检查中的数据流

```text
三层 JSON 配置
  -> sh-guard-policy
       rules: sh-guard-rule 列表
       config-error: 配置是否损坏

一个 AST 中的一次命令调用
  -> invocation（walker 输出的关联列表）

invocation × policy 中的每条 rule
  -> 零个或多个 sh-guard-violation

全部 violation + 配置错误状态
  -> 一个 sh-guard-decision
       effect = allow | block
       risk = none | forbidden
       violations = 全部命中记录
       parse-error = 预留的解析错误字段（PR 2 未写入）

decision
  -> tool_call 的 continue 或 block
```

## 2\. sh-guard-policy：当前生效的策略

`sh-guard-policy` 是一次配置加载后的完整策略快照。

| 字段           | 类型                 | 含义                                            |
| -------------- | -------------------- | ----------------------------------------------- |
| `rules`        | `sh-guard-rule` 列表 | 三层配置按规则 ID 合并后得到的规则集合。        |
| `config-error` | `string?` 或 `#f`    | `#f` 表示配置有效；字符串表示配置损坏及其原因。 |

`config-error` 属于安全状态，不是一条可被优先级覆盖的普通规则。存在配置错误时，受管 bash 调用必须 block，即使用户配置了高优先级 allow 也不能放行。

构造函数与访问器：

- `make-sh-guard-policy rules config-error`
- `sh-guard-policy? value`
- `sh-guard-policy-rules policy`
- `sh-guard-policy-config-error policy`

## 3\. sh-guard-rule：一条已校验的匹配规则

`sh-guard-rule` 描述“什么样的命令调用会命中，以及命中后产生 allow 还是 block”。它是从 JSON 校验后得到的记录，不是已经发生的违规事件。

| 字段                 | 类型                   | 含义                                                                                               |
| -------------------- | ---------------------- | -------------------------------------------------------------------------------------------------- |
| `id`                 | 非空字符串             | 稳定且层内唯一的规则 ID；用户/项目层可用相同 ID 覆盖上层规则。                                     |
| `effect`             | `'allow` 或 `'block`   | 命中时建议的外部效果。                                                                             |
| `priority`           | 整数                   | 命中记录的优先级；数值越大优先级越高，缺省为 0。                                                   |
| `command`            | 非空字符串或 `#f`      | 要匹配的命令名；匹配前规范化路径、大小写和 Windows 可执行后缀。`#f`（缺省）或 `"*"` 表示任意命令。 |
| `args`               | 字符串列表或 `#f`      | `#f` 表示不限制完整参数；列表表示静态参数必须逐项、完整相等。                                      |
| `subcommand`         | 字符串或 `#f`          | 可选的首个非选项子命令条件，例如 `git` 的 `reset`。                                                |
| `required-options`   | 字符串列表             | 必须全部出现的选项。                                                                               |
| `forbidden-options`  | 字符串列表             | 出现任一项就不满足该规则。                                                                         |
| `dynamic-args`       | `"allow"` 或 `"block"` | 动态参数条件；含动态参数时只有 `"block"` 的规则可匹配。                                            |
| `reason`             | 字符串                 | 命中记录携带的人类可读原因。                                                                       |
| `tool`               | 非空字符串             | 该规则作用于哪个工具：`"bash"` / `"edit"` / `"write"`；缺省 `"bash"`。                             |
| `path-prefix`        | 非空字符串或 `#f`      | 写目标路径前缀条件；`#f` 表示不限制路径。相对 cwd 解析后按路径分量比较。                           |
| `path-prefix-negate` | 布尔                   | 对 `path-prefix` 取反：`#t` 表示写目标**不在**该前缀内才命中。需与 `path-prefix` 同时出现。        |

“动态参数”包括变量引用、波浪号和命令替换等无法在静态分析时得到唯一字符串的参数。block 规则缺省使用 `"block"`，allow 规则缺省使用 `"allow"`；因此普通 allow 不会因未知参数而自动命中。

构造函数与访问器：

- `make-sh-guard-rule id effect priority command args subcommand required-options forbidden-options dynamic-args reason tool path-prefix path-prefix-negate`
- `sh-guard-rule? value`
- `sh-guard-rule-id rule`
- `sh-guard-rule-effect rule`
- `sh-guard-rule-priority rule`
- `sh-guard-rule-command rule`
- `sh-guard-rule-args rule`
- `sh-guard-rule-subcommand rule`
- `sh-guard-rule-required-options rule`
- `sh-guard-rule-forbidden-options rule`
- `sh-guard-rule-dynamic-args rule`
- `sh-guard-rule-reason rule`
- `sh-guard-rule-tool rule`
- `sh-guard-rule-path-prefix rule`
- `sh-guard-rule-path-prefix-negate rule`

## 4\. sh-guard-violation：一次规则命中记录

`sh-guard-violation` 表示“某条 rule 确实匹配了某个实际命令调用”。名称沿用 Guard 的匹配诊断模型，但它**不必然表示违规，也不必然导致 block**：`effect = allow` 的命中也会记录为 violation，用于优先级汇总与诊断。

例如，同一条 `echo ok` 同时命中优先级 10 的 allow 和优先级 20 的 block，会产生两条 violation；最终 decision 为 block，并保留两条命中记录。

| 字段       | 类型                 | 含义                                                                                                          |
| ---------- | -------------------- | ------------------------------------------------------------------------------------------------------------- |
| `rule-id`  | 字符串               | 命中的规则 ID；内部安全错误使用 `config.error`、`input.error`、`analysis.error`、`internal.block` 等保留 ID。 |
| `effect`   | `'allow` 或 `'block` | 本次命中建议的效果。                                                                                          |
| `priority` | 整数                 | 从规则复制的优先级。                                                                                          |
| `reason`   | 字符串               | 可直接用于 block reason 的诊断信息。                                                                          |
| `command`  | 字符串或 `#f`        | 实际匹配的命令及静态参数；动态参数显示为 `<dynamic>`。配置或输入错误可为 `#f`。                               |
| `dynamic?` | 布尔值或 `#f`        | 实际调用是否含动态参数；非命令错误可为 `#f`。                                                                 |

构造函数与访问器：

- `make-sh-guard-violation rule-id effect priority reason command dynamic?`
- `sh-guard-violation? value`
- `sh-guard-violation-rule-id violation`
- `sh-guard-violation-effect violation`
- `sh-guard-violation-priority violation`
- `sh-guard-violation-reason violation`
- `sh-guard-violation-command violation`
- `sh-guard-violation-dynamic? violation`

## 5\. sh-guard-decision：一次检查的最终决策

`sh-guard-decision` 是 Guard 对**一次完整 bash 文本或一次 AST 检查**给出的最终结论。它回答的是“整个工具调用最终允许还是阻止”，而不是“某条规则是否命中”。

| 字段          | 类型                      | 含义                                                                                         |
| ------------- | ------------------------- | -------------------------------------------------------------------------------------------- |
| `effect`      | `'allow` 或 `'block`      | 唯一外部决策；`allow` 对应扩展事件 continue，`block` 阻止真实执行器。                        |
| `risk`        | `'none` 或 `'forbidden`   | 决策风险摘要；allow 为 `none`，block 为 `forbidden`。当前没有审批或 ask 状态。               |
| `violations`  | `sh-guard-violation` 列表 | 本次检查产生的全部命中记录，包含未决定最终结果的低优先级记录。                               |
| `parse-error` | 字符串或 `#f`             | 为解析错误预留的字段；PR 2 的适配器未写入该字段，解析失败统一表现为 `analysis.error` block。 |

决策规则：

1. 配置错误、输入错误、解析失败和分析失败直接产生 block；这类安全错误不能被普通 allow 规则覆盖。
2. 没有命中记录时产生 allow，`violations` 为空。
3. 有命中记录时，先选最高 `priority` 的记录。
4. 最高优先级中只要有 `block`，最终 decision 就是 `block`；否则为 `allow`。
5. `violations` 保留全部命中项，不只保留最高优先级项，以便诊断规则交互。

构造函数与访问器：

- `make-sh-guard-decision effect risk violations parse-error`
- `make-sh-guard-allow`：构造无命中的 allow。
- `make-sh-guard-block reason [rule-id]`：构造单条 block violation 的安全错误决策，缺省 ID 为 `internal.block`。
- `sh-guard-decision? value`
- `sh-guard-decision-effect decision`
- `sh-guard-decision-risk decision`
- `sh-guard-decision-violations decision`
- `sh-guard-decision-parse-error decision`

## 6\. sh-guard-permission：一次写权限请求

`sh-guard-permission` 表示已接入命令（如 `cp`、`sed -i`）解析参数后产生的一次写权限请求。命令模块构造它，walker 把其中可静态确定的 `path` 解析为写目标后参与路径规则裁决。

| 字段     | 类型                             | 含义                                                                                                                                                                                                                |
| -------- | -------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `kind`   | symbol                           | 权限类型，目前固定为 `'write`。                                                                                                                                                                                     |
| `path`   | 字符串或 `'unknown-write-target` | 写目标路径；动态参数无法静态确定时为 `'unknown-write-target`，fail-closed。                                                                                                                                         |
| `entry?` | 布尔                             | 是否为目录项变更（如 `mv` 源重命名、`touch -h` 只改符号链接本身）。`#t` 时 walker 解析父目录并保留最终项名（不跟随最终符号链接），policy 按词法路径裁决，不做 link-free 物理校验；`#f` 为普通写，按写穿透路径解析。 |

构造函数与访问器：

- `make-sh-guard-permission kind path entry?`
- `sh-guard-permission? value`
- `sh-guard-permission-kind permission`
- `sh-guard-permission-path permission`
- `sh-guard-permission-entry? permission`

## 7\. 三者的最小关系示例

```scheme
(define rule
  (make-sh-guard-rule
    "echo.example" 'block 10 "echo" '("Hello World") #f
    '() '() "block" "example command is blocked"))

(define policy (make-sh-guard-policy (list rule) #f))

;; 实际命令 echo "Hello World" 命中 rule 后：
(define hit
  (make-sh-guard-violation
    "echo.example" 'block 10 "example command is blocked"
    "echo Hello World" #f))

(define decision
  (make-sh-guard-decision 'block 'forbidden (list hit) #f))

(sh-guard-decision-effect decision) ; => block
(sh-guard-violation-rule-id hit)    ; => "echo.example"
```

这里 `rule` 是规则定义，`hit` 是规则命中事实，`decision` 是工具调用最终必须被拦截的结论。
