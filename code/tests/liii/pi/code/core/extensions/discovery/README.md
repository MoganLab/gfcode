# (liii pi code core extensions discovery) 模块函数分类索引

`(liii pi code core extensions discovery)` 提供扩展目录扫描与多层级扩展发现能力。

使用时导入：

```scheme
(import (liii pi code core extensions discovery))
```

## 查看函数文档

```bash
gf doc pi-scan-extension-dir
gf doc pi-discover-extensions
gf doc pi-default-builtin-extensions-dir
```

## 函数分类索引

### 扩展发现

- `pi-scan-extension-dir` - 扫描扩展目录，返回其中的扩展入口脚本路径。多文件扩展包目录下任意深度子目录中的 `.scm` 均为内部子库，不作为独立扩展发现
- `pi-discover-extensions` - 按内置、用户级、项目级与显式路径合并发现扩展
- `pi-default-builtin-extensions-dir` - 获取内置扩展目录的默认位置


## 补充说明（源码注释迁移）

- `--no-guard` 开关：置位后 discovery 直接过滤掉内置 guard 扩展，guard 不注册 tool_call 监听器，也就没有任何 guard 规则生效。只用进程内 flag + argv，绝不写环境变量：putenv 会被子进程继承，agent 启动的 gf pi 会跟着变成 no-guard。TUI 的 agent 跑在 go 起的独立 s7 会话，主会话的进程内 flag 对 worker 不可见；但 worker 与主会话同进程、共享 argv，故再从 `(command-line)` 兜底识别 `--no-guard`，保证 worker 会话同样生效。
- 源码树内的扩展候选目录：除 `.gf/gfcode` 外，各 domain 根下的 `gfcode/` 目录（如 `review/gfcode`、`web-search/gfcode`）也参与内置发现；同一 `gfcode` 目录只收录一次。
- 当 load-path 含项目仓库的父目录（如 `"."` 解析到 `~/git`）时，会发现名为 `gfcode` 的项目仓库根目录（`~/git/gfcode`，含 `gfproject.json`）。该目录是包源码树，其下 `.scm` 声明为 `(liii pi ...)` 等非扩展库，一旦被当作扩展目录扫描会触发大量 "failed to load extension" 警告。故收录前排除自身含 `gfproject.json` 的 `gfcode/` 目录（项目根标记）。
- 先绝对化：load-path 常含 `"."`，其 `path-name` 为空会绕过 domain 判定；`gf test` 以 domain 根为 cwd 时 `"."` 即 `app/` 等，其 `gfcode/` 是内部库子树，必须按绝对化后的域名跳过。跳过 domain 库根：`gfproject.json` 声明的 domain 根目录下的 `gfcode/` 是 domain 内部库子树而非扩展目录。
- 纯词法绝对路径规范化：解析为绝对路径并折叠 `.` 和 `..` 段，统一为 Posix 斜杠风格。不调用 `path-resolve`（realpath），以便保留软链接结构（如 `~/.gf/gfcode/<name>` 指向外部开发源码），保证其相对前缀与扩展库名推导正常工作。
- 多文件扩展包：`gfcode/<dir>/` 下存在 `index.scm` 时，只有 `index.scm` 是扩展入口（导出 extension 工厂），同目录其余 `.scm` 为内部子库，不作为独立扩展加载。guard 扩展入口固定为 `(gfcode guard index)`，key 为 `"guard/index"`。
- 项目根：cwd 向上最近的 `gfproject.json` 所在目录；源码树 domain 扫描与项目级 `.gf/gfcode` 均以它为基准。内置层扫描目录见 `%resolve-builtin-dirs`；按归一化路径去重，同名扩展由 `%merge-extension-layer` 仲裁。内置扩展与项目扩展统一位于 `.gf/gfcode`：cwd 的 `.gf/gfcode` 即内置目录时只扫描一次，避免同名副本重复注册；用户级 `~/.gf/gfcode` 作为中间层。
