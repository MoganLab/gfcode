# (liii pi code cli args) 命令行参数解析测试导览

`(liii pi code cli args)` 解析 `gf pi` 的命令行参数：布尔开关、带值参数、
可重复参数（`--skill`/`--append-system-prompt`）、位置消息与未知标志
收集，以及会话名规范化与 review 类标志组合校验。

## 模块组成

- `tools/pi/liii/pi/code/cli/args.scm` — 参数解析实现

## 运行测试

```bash
bin/gf test tools/pi/tests/liii/pi/code/cli/args/
```

## 测试文件索引

- `parse-pi-args-test.scm` — `parse-pi-args`：默认值、带值/可重复参数、位置消息与未知标志
- `pi-normalize-session-name-test.scm` — `pi-normalize-session-name`：换行折叠与无效输入
- `pi-validate-review-flags-test.scm` — `pi-validate-review-flags`：合法通过与非法组合抛错
- `skills-args-test.scm` — 技能参数 `--skill`/`--skills`/`--no-skills` 解析


## 补充说明（源码注释迁移）

- 统一扩展加载入口：经 `pi-discover-extensions` 做层级仲裁（内置 → `~/.gf/gfcode` → 项目级 `.gf/gfcode`），同名只加载胜出副本。若先加载内置再补加载用户级同名副本，listeners/prompt-injectors/validators/augmenters 等 append 型注册会重复挂载（事件双发、注入双份），故内置与用户级必须一次性按仲裁结果加载，不能分两批。
