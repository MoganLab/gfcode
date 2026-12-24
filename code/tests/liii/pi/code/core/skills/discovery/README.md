# (liii pi code core skills discovery) 技能目录发现测试导览

`(liii pi code core skills discovery)` 递归扫描技能目录：默认目录按
「gf 优先、pi 兼容」合并（`$GF_CONFIG_DIR/skills` → `~/.gf/agent/skills`
优先，`$PI_CODING_AGENT_DIR/skills` → `~/.pi/agent/skills` 兼容，项目级
优先扫描当前目录 `.gf/skills`，同时兼容 `.pi/skills`），另支持 `--skill`
显式路径；SKILL.md 边界
停止递归、跳过隐藏目录与 `node_modules`、未写 name 时回退父目录名、
同名冲突首见胜出并输出 collision 警告。

## 模块组成

- `tools/pi/liii/pi/code/core/skills/discovery.scm` — 目录发现与去重实现

## 运行测试

```bash
bin/gf test tools/pi/tests/liii/pi/code/core/skills/discovery/
```

## 测试文件索引

- `pi-load-skills-test.scm` — `pi-load-skills`：多源合并、边界保护、隐藏目录/node\_modules 跳过、父目录名回退与 Winner/Loser 冲突去重


## 补充说明（源码注释迁移）

- 从解析后的 frontmatter 构建 `<pi-skill>` 记录；未指定 name 且文件为 SKILL.md 时回退到父目录名。单个文件加载为 `<pi-skill>`。
- 递归扫描目录发现技能；边界保护包含 SKILL.md 即为技能根目录停止向下递归。
- 默认技能目录：gf 配置目录（`GF_CONFIG_DIR` -> `~/.gf/agent`）优先，pi agent 目录（`PI_CODING_AGENT_DIR` -> `~/.gf/agent`）作为可覆盖层，项目级 `.gf/skills` 优先，同时兼容上游 `.pi/skills`。符号链接指向同一文件静默跳过；同名冲突首见胜出（Winner）次者记录 collision 警告。
- 高层技能加载器：显式路径与默认目录多源合并，冲突去重策略 Winner/Loser 首见胜出次者输出 collision 警告。
