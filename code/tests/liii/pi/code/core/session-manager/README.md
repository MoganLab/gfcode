# (liii pi code core session-manager)

会话文件的**定位、创建、读取与持久化**：决定会话写到哪个文件、把条目写进去、再把它们读回来。

```scheme
(import (liii pi code core session-manager))
```

> 本文只讲**布局、流程与关键行为**。逐函数的签名与参数以 `gf doc` 为准——实现会变，这里不重复代码细节。

## 目录与文件布局

```
<agent-dir>/sessions/--<encoded-cwd>--/<timestamp>_<session-id>.jsonl
```

### `<agent-dir>`：默认 `~/.pi/agent`

会话放在**上游 pi 的 agent 目录**下，默认 `~/.pi/agent`，可用环境变量 `PI_CODING_AGENT_DIR` 覆盖。

这是为了**与 pi 双向兼容**——目录布局与文件格式都和 pi 保持一致：

- gfcode 写出的会话，pi 可以直接打开、继续；
- pi 写出的会话，gfcode 也可以直接打开、继续。

别和**配置目录**混淆：settings、模型等配置在 `~/.gf/agent`，会话始终在 `~/.pi/agent/sessions`。

### 命名规则

- **目录名**由工作目录编码而来：剥掉一个前导分隔符，把 `/`、`\`、`:` 全部换成 `-`，两端加 `--`。同一个目录在 Windows 上无论用 `/` 还是 `\` 书写，都得到同一个名字。
  - `/home/da/git/goldfish` → `--home-da-git-goldfish--`
  - `C:\Users\darcy\git\gfcode2` → `--C--Users-darcy-git-gfcode2--`
- **文件名**是 `<ISO 时间戳>_<session-id>.jsonl`，时间戳里的 `:` 与 `.` 换成 `-`。文件名以时间戳开头，所以**按文件名字符序降序即等价于「最新创建的会话」**。
- **首行是会话头**（`type: "session"`）。会话 id 从**文件内容**读取，不从路径推断——会话可以改名或移动。

## 一次会话的生命周期

```scheme
;; 1. 决定写哪个文件（新会话会建目录并写会话头）
(let-values (((sfile sdir) (setup-session-file parsed cfg cwd)))
  ;; 2. 组首轮消息（恢复会话时带上历史）
  (let ((msgs (setup-initial-messages parsed initial-msg sdir)))
    ;; 3. 运行中持续写入
    (persist-new-messages! sfile '() all-msgs)
    (append-bash-execution! sfile "ls" output 0)
    (append-session-state-entry! sfile "model_change" '(("model" . "gpt-x")))))
```

恢复会话时，第 1 步返回既有文件（不新建、不追加），第 2 步把历史消息接在本轮用户输入之前。

## 函数分组

| 分组 | 函数 |
| --- | --- |
| 目录与路径 | `encode-cwd-to-session-dirname` `get-sessions-root` `get-session-dir` `resolve-session-dir` `make-session-file-path` `find-latest-session-file` `resolve-resume-session-file` |
| 会话文件创建 | `setup-session-file` `save-session-header!` `save-session-message!` |
| 读取 | `read-session-id` `read-session-history` |
| 持久化 | `persist-new-messages!` `append-bash-execution!` |
| 再导出 | `append-session-entry-at-leaf!` `append-session-entry!` `append-session-state-entry!` `find-last-session-message-id` `pi-normalize-session-msg` `pi-entry-to-context-messages` `assoc` |

路径类函数返回**字符串**（文件名拼接与比较都按字符串处理），`agent-dir` 入参可以是 path 对象或字符串。

## 关键行为

### 会话目录解析优先级（`resolve-session-dir`）

```
--session-dir  >  PI_CODING_AGENT_SESSION_DIR  >  settings.sessionDir  >  默认
```

- 覆盖值若不是字符串、或去掉首尾空白后为空，视为**未设置**，继续往下找。
- 覆盖路径会展开 `~` 并按 cwd 解析相对路径，然后**直接**作为会话目录：不做 cwd 编码，也不追加 `sessions/<encoded-cwd>` 子目录。

### 恢复来源优先级（`resolve-resume-session-file`）

```
显式 --session-file  >  --continue（目录内最新会话文件）  >  #f（新会话）
```

### `setup-session-file` 的三种结局

| 情况 | 返回 |
| --- | --- |
| `--no-session` | `(values #f #f)`——后续写入函数收到 `#f` 时静默不写 |
| 有恢复来源 | `(values 恢复文件 sdir)`——不新建、不追加 |
| 新会话 | 建好会话目录、生成 session id、写会话头，返回 `(values 新文件 sdir)` |

### `setup-initial-messages` 只组列表，不落盘

本轮输入非空时作为一条用户消息；若有恢复来源，则把读回的历史接在它前面。它**不写任何文件**。

### 读写语义

- **`read-session-id`**：读首行会话头里的 id；首行不是合法会话头时抛 `value-error`。
- **`read-session-history`**：文件不存在返回空列表；只返回 `type` 为 `message` 的记录，会话头、状态、压缩等条目与无法解析的行一律跳过；结果是按文件顺序排列的**裸消息 alist**（`role` 在第一层）。
- **`save-session-message!`**：消息可以传已序列化的 JSON 文本，也可以传消息记录；两者都写成一条 `type` 为 `message` 的条目。
- **`persist-new-messages!`**：`sfile` 为 `#f` 或没有新消息时不写；只写尚未持久化的后缀，并把这批新消息串成一条线性链（父条目从文件末条记录起，逐条指向上一条新消息）。
- **`append-bash-execution!`**：输出先按 bash 工具同一套规则截断（保留尾部并附截断说明），写成 `role` 为 `bashExecution` 的消息条目；`excluded?` 为真时标记为不进 LLM 上下文；`sfile` 为 `#f` 时返回 `#f`；返回新条目 id。

### 写入容错

所有落盘最终都走 `append/` 子库的底层追加：写入失败会退避重试（Windows 上新建文件可能被杀毒 / 索引短暂锁定），耗尽抛 `io-error`。

## 子库导览

| 子库 | 职责 |
| --- | --- |
| [`append/`](append/README.md) | 条目追加、末条记录 id 查询、状态条目写入 |
| [`messages/`](messages/README.md) | 会话条目 → LLM 上下文消息的映射 |
| [`normalize/`](normalize/README.md) | 会话消息规范化 |

## 查看函数文档

```bash
gf doc setup-session-file
gf doc resolve-session-dir
gf doc resolve-resume-session-file
gf doc read-session-history
gf doc persist-new-messages!
gf doc append-bash-execution!
```
