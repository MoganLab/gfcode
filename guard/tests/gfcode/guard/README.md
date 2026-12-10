# (gfcode guard index)：插件入口与模块索引

`(gfcode guard index)` 是 Guard 唯一的扩展入口，文件为 `guard/gfcode/guard/index.scm`。扩展发现机制规定：某目录存在 `index.scm` 时只把它作为入口，同目录其余 `.scm` 为内部子库，不会被单独加载。这与 `review`、`web-search` 的包结构一致。

> 历史教训：曾一度把内部子库放进 `guard/gfcode/guard/` 却保留单文件入口 `guard/gfcode/guard.scm`，导致 6 个子库被当成独立扩展加载、报 `unbound variable extension`（`gf pi --help` 出现 WARN）。包入口是修复该问题的必要条件。

本分支在七模块拆分基础上裁剪为精简版：内置默认 policy 仅启用一个 `default` 集合，该集合通过 rule-id 字符串引用内置规则库 `resources/rules/<id>.json`：拦截工作区外的 `edit` / `write`，并用 `@tmpdir` token 放行系统临时目录。rule-id 引用机制已落地（去 `resources/rules/<id>.json` 读文件加载）。

规则库里另有两条**默认不启用**的只读规则 `block.edit.inside-workspace` / `block.write.inside-workspace`（工作区内禁止 `edit` / `write`），供宿主通过 `(gfcode guard overlay)` 临时叠加（code-review 审查会话即用此机制）。

## 扩展入口

```scheme
(import (gfcode guard index))
(extension api)       ; => "guard-loaded"
(extension api ctx)   ; => "guard-loaded"
```

`extension` 不返回 decision；后续工具调用由监听器返回 continue 或 block。监听器使用扩展上下文的 cwd 加载项目策略；没有上下文时使用 `"."`。

## 内部模块

| 模块                          | 职责                                           | 文档                                             |
| ----------------------------- | ---------------------------------------------- | ------------------------------------------------ |
| `(gfcode guard types)`        | policy、rule、violation、decision 核心数据模型 | [types/README.md](types/README.md)               |
| `(gfcode guard config)`       | 三层 JSON 读取、校验、按 ID 合并及配置错误状态 | [config/README.md](config/README.md)             |
| `(gfcode guard overlay)`      | 临时叠加内置规则 rule-id，作用域结束后恢复     | [overlay/README.md](overlay/README.md)           |
| `(gfcode guard walker)`       | 无副作用的 sh-stem 全树遍历和动态性标记        | [walker/README.md](walker/README.md)             |
| `(gfcode guard policy)`       | 命令匹配、命中记录和 allow/block 汇总          | [policy/README.md](policy/README.md)             |
| `(gfcode guard ast)`          | 将 walker 和 policy 组合为宿主无关 API         | [ast/README.md](ast/README.md)                   |
| `(gfcode guard tool-adapter)` | bash payload、解析错误和扩展事件适配           | [tool-adapter/README.md](tool-adapter/README.md) |
| `(gfcode guard readonly)`     | --read-only 开关与 bash 写意图分析             | [readonly/README.md](readonly/README.md)         |

这些内部子库只由插件入口或其依赖导入，不作为额外扩展入口。包入口的加载与拦截集成测试见 [index/README.md](index/README.md)。

## 默认行为

内置默认 policy 启用 `default` 集合，经 rule-id 引用以下规则：

开启临时叠加层时（如审查会话），叠加规则在三层合并结果之上生效，窗口结束后恢复。审查窗口内工作区写入被禁止，但 `@tmpdir` 下的临时副本仍由高优先级 allow 规则放行。

- `block.edit.outside-workspace` / `block.write.outside-workspace`（priority 20）：拦截工作区（cwd）之外的 `edit` / `write`；
- `allow.edit.tmpdir` / `allow.write.tmpdir`（priority 30）：放行系统临时目录内的 `edit` / `write`。`pathPrefix` 取特殊 token `@tmpdir`，展开顺序 `TMPDIR` \> `TEMP` \> `TMP` \> `/tmp`；token 只在规则侧展开，工具入参路径不变。

其他未命中调用 allow。配置错误、bash 输入错误、shell 解析失败和 AST 分析失败也 block。`read` 工具不在 Guard 策略管辖范围内（仍受 MSYS 路径预检保护）。

`--read-only` 模式（`gf pi --read-only`）置位 `(gfcode guard readonly)` 的进程级开关后，bash 工具中对文件/目录的改动操作一律拦截（见 [readonly/README.md](readonly/README.md)）：写文件的重定向、恒变命令与多功能命令的非只读子命令均 block。edit / write 工具的只读约束仍由策略（叠加层或后续规则）负责。

Guard 不实现审批 UI、yolo 或完整操作系统沙箱。
