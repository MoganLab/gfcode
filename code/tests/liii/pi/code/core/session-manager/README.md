# (liii pi code core session-manager) 模块函数分类索引

`(liii pi code core session-manager)` 提供会话文件的创建、目录解析、条目读写与消息持久化能力。

使用时导入：

```scheme
(import (liii pi code core session-manager))
```

## 子库导览

- `append/` - 会话条目追加与消息 ID 查找
- `messages/` - 会话条目到上下文消息的映射
- `normalize/` - 会话消息规范化

## 查看函数文档

```bash
gf doc get-session-dir
gf doc make-session-file-path
gf doc setup-session-file
```

## 函数分类索引

### 会话目录与路径
- `encode-cwd-to-session-dirname` - 将工作目录路径编码为会话目录名
- `get-session-dir` - 获取当前工作目录对应的会话目录路径
- `get-sessions-root` - 获取会话根目录路径
- `resolve-session-dir` - 解析当前会话使用的会话目录
- `make-session-file-path` - 生成会话文件的完整路径
- `find-latest-session-file` - 查找会话目录中最近修改的会话文件
- `resolve-resume-session-file` - 解析需要恢复的会话文件路径

### 会话文件读写
- `read-session-history` - 读取会话文件中的历史记录
- `save-session-header!` - 写入会话文件头条目
- `save-session-message!` - 写入一条会话消息条目
- `setup-session-file` - 创建会话文件并写入头部条目
- `setup-initial-messages` - 将会话初始消息写入会话文件
- `persist-new-messages!` - 将新产生的消息持久化到会话文件
- `append-bash-execution!` - 向会话文件追加一条 bash 执行记录


## 补充说明（源码注释迁移）

- 恢复来源解析（session-file / continue 优先级的单一事实源）：显式 session-file 优先，其次 `--continue` 取目录最新会话，否则 `#f`（新会话）。
- 将 `!` 命令的执行结果作为 bashExecution 消息追加到会话文件（对齐 pi 的 `recordBashResult`）：输出经 bash 工具同款保尾 2000 行 / 50KB 截断后再落盘；`excluded?` 为 `#t`（`!!` 前缀）时标记 `excludeFromContext`，投影时跳过；sfile 为 `#f`（`--no-session`）时静默无操作；Windows 下新建文件可能被杀毒/索引短暂锁定（读或写均可能瞬时失败），整体带退避重试。返回新条目 id（未写入时返回 `#f`）。
- 对齐 pi 的 `getDefaultSessionDirPath`：`--${resolvedCwd.replace(/^[/\\]/, "").replace(/[/\\:]/g, "-")}`--。先经 `(path)` 归一（Windows 上 `/` 与 `\` 混写输入归一为同一 path），再剥前导分隔符一位，并把 `/`、`\`、`:` 全部替换为 `-` 得到单层扁平目录名。替换规则与 pi 一致无平台差异；调用方传入的 cwd 为绝对路径。
- agent-dir 为 path 对象：会话根目录 `<agent-dir>/sessions/`。会话目录仍以字符串返回（会话文件名拼接与比较均按字符串处理）。非空字符串判定：空白字符串视为未设置。
- 会话目录解析（对齐 pi 的会话目录选择优先级）：`--session-dir` > `PI_CODING_AGENT_SESSION_DIR` > settings 的 `sessionDir` > 默认。覆盖路径经 `~` 展开与 cwd 相对解析后直接作为会话目录（不做 cwd 编码、不追加 `sessions/<encoded-cwd>` 子目录）；`opt-env` 为可选的显式环境表（`(("NAME" . "value") ...)`），缺省读真实环境。
- 会话可改名或移动，读取 Pi v3 首行的 id，不从文件路径推断。header 用 record + `pi-session-entry->json` 构造：cwd 在 Windows 上含反斜杠，避免手工拼接产生非法 JSON 转义。JSON 解出的数组是 vector，归一化为 list（键恒为 string，见 `save-session-message!`）。实现在 `(liii pi code core session-manager normalize)`，此处再导出。
