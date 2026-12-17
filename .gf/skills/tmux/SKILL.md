---

name: tmux
description: 使用 tmux（包括 Windows 上的 psmux）启动和控制交互式程序，发送消息、捕获输出并恢复会话。用户要求在 tmux 中运行 gf pi、与已有会话交互、观察终端输出，或遇到 no server running、会话消失等问题时使用。

---

# tmux

通过 tmux 操作交互式程序。始终检查会话是否存活、观察命令输出，并避免在状态未知时重复发送消息。

## 基本约定

- 使用固定的描述性会话名（如 `gf-pi-hello`），跨调用复用；`$SESSION` 等变量只在单次 shell 调用内有效。
- 每次 `send-keys`/`capture-pane` 前先 `has-session` 检查；失败就报告实际错误，不要假装成功。
- 不要用 `kill-server` 或清理所有会话解决单个会话问题；未经同意不关闭用户已有会话。
- 向已运行会话发消息时，**文本与 `Enter` 拆成两次 `send-keys`，中间 `sleep 1`**（合并写法在 psmux 下会吞 Enter，详见第 3 节）。首条消息优先用启动参数。

## 0\. gfsh 不是 bash（重要）

本 harness 的 shell 是 **gfsh**（基于 Windows cmd），不是 bash。照搬 bash 写法会报错。实测限制：

- 没有 `disown`/`nohup`/`setsid`/`while`（用 `for`）；**`break`/`continue` 也不可用**（`gfsh: break: command not found`），`exit` 会终止整个工具调用而非跳出循环。早停用**标志位门控**：设 `done=0`，循环体用 `if [ "$done" -eq 0 ]; then ... fi` 包裹，满足条件时 `done=1`，循环空转到结束。
- `$HOME`/`$TMPDIR` 未定义；用 `$USERPROFILE`/`$TMP`。位置参数 `$0`/`$1` 等同样未绑定，不能用 `echo $0` 探测 shell。**引用任何未绑定变量会让该条命令失败**（`gfsh: HOME: unbound variable`，而非展开为空）：整条 bash 调用只有这一条命令时什么都不会输出；用 `;` 串联多条时，**前面的命令仍正常执行并输出**，仅含未绑定变量的那条失败、整个调用以非零退出。需先确认变量已赋值再引用，或拆成只引用已定义变量的命令。
- `cygpath` 不存在；但 `mktemp -d -t gf-pi-XXXXXX` 已直接返回 Windows 风格路径（`C:\Users\...\Temp\gf-pi-XXXXXX`），无需转换。
- **`$(...)` 内部不能含管道/分号/重定向**：`$(echo hi | head -1)`、`$(ls /x 2>/dev/null)`、`$(a; b)` 均报 `unknown arg expansion node`。简单嵌套 `"$(echo "$(echo nested)")"` 反而可行。规则：`$(...)` 内只放单条命令；需要管道/过滤/重定向时拆成多步——先把 `$()` 结果赋给变量，再用 `for`/`rg`/`tail` 等单独处理，或直接对目录用 `rg` 递归搜索规避 glob。
- 避免 `>&2`（触发 `Guard analysis failed`）；普通 `echo` 即可。

## 1\. 检查环境与会话

```bash
command -v tmux
tmux -V
tmux list-sessions          # 无服务端时返回非零，不一定是安装故障
```

Windows 下错误前缀可能是 `psmux`，仍按 tmux 处理。本环境 `tmux -V` 实测打印两行——先 `tmux 3.4.0` 再 `psmux 3.4.0 (...)`——scoop 的 `tmux` 与 `psmux`/`psmux.exe` 是同一个 shim（`command -v` 均指向 `scoop\shims\psmux.exe`），所以 `tmux new-session` 与 `psmux.exe new-session` 完全等价，示例混用两者只是习惯，不必特意换名。

```bash
SESSION='gf-pi-hello'
tmux has-session -t "$SESSION" 2>/dev/null    # 返回成功才能继续操作该会话
```

## 2\. 启动交互式程序

### 用 `&` 后台启动 new-session（推荐）

实测在本 gfsh 里，**`&` 把 `new-session` 放后台** 能让 psmux 服务端脱离单次工具调用的进程回收，跨多次调用稳定存活，模型正常回复。前台 `new-session -d`、`start-server`、`cmd /c start /B`、`Start-Process` 在本环境均未能稳定让服务端存活。后台进程由 gfsh 记录到 `~/.gf/shell/jobs/`。

```bash
SESSION='gf-pi-hello'
SESSION_DIR="$(mktemp -d -t gf-pi-XXXXXX)"            # 已是 Windows 风格路径，直接用
echo "SESSION_DIR=$SESSION_DIR"                        # 记录，供恢复/核对 jsonl

if tmux has-session -t "$SESSION" 2>/dev/null; then
  echo "Session already exists: $SESSION"
else
  psmux.exe new-session -d -s "$SESSION" -- gf pi --session-dir "$SESSION_DIR" hello &
fi

sleep 6
tmux has-session -t "$SESSION" 2>/dev/null && \
  tmux capture-pane -p -t "$SESSION" -S -100
```

- `&` 会在 stdout 先打印一行 `[bg] pid=<n> log=<jobs 日志路径>`（如 `...\.gf\shell\jobs\<日期>\<序号>.log`），这是 gfsh 登记后台作业的正常回显，不是报错；其后 `sleep 6` 再 `has-session` 即可确认服务端存活。
- 首条消息追加到 `--` 之后（上例末尾的 `hello`）作为启动参数，**最可靠**：绕过 TUI 输入框，不存在 Enter 被吞。需要发首条消息时优先用启动参数；只有向**已运行**会话追加消息才用第 3 节的两次 send-keys。
- 显式指定要运行的程序，不要假设新窗格默认运行 `gf pi`。
- **不要给 tmux 子进程传 `--model`**：模型由外层 `gf pi -p --model ...`（代理/父进程）统一指定，子 `gf pi` 应是普通启动（仅 `--session-dir` + 可选首条消息）。子进程再加 `--model` 会覆盖或冲突外层设定。
- `&` 仍不能保证服务端永久存活（harness/Job 偶发清理），务必配合隔离 `--session-dir` 以便 `--continue` 恢复。

### `Start-Process` 作为备选

若 `&` 异常，可改用（本环境实测未稳定生效，仅作备选）：

```bash
powershell.exe -NoProfile -Command "Start-Process psmux.exe -ArgumentList 'new-session','-d','-s','$SESSION','--','gf','pi','--session-dir','$SESSION_DIR','hello' -WindowStyle Hidden"
```

### 为什么用 `--session-dir` 隔离会话存储

`gf pi` 把对话以 `*.jsonl` 落盘到"按 cwd 命名的会话目录"下（默认 `~/.gf/agent/sessions/<cwd 编码>`）。`--continue` 在该目录里按**文件名（ISO 时间戳前缀）字典序**取最大一个作为"最新会话"恢复，不读 mtime、不校验哪个进程在用。

当外层 agent 与子 `gf pi` 同 cwd 时，外层对话往往是字典序最大的，裸 `gf pi --continue` 会恢复**外层对话**（窗格里出现外层对话内容就是信号）。因此**为每个 tmux 子对话指定独立 `--session-dir`**（如 `mktemp -d`），`--continue` 只在该隔离目录里找"最新"，互不污染。把该目录路径记录下来供后续恢复复用。

- 不要复用项目本身的会话目录或默认目录。
- `--no-session` 关闭落盘，则 `--continue` 无法恢复，仅用于一次性运行。

## 3\. 发送消息并观察输出

`gf pi` 兼容 Pi 的 TUI 约定，**提交键是 `Enter`**；模型工作时按 Enter 提交的消息会作为 "steering message" 排队，等当前工具调用结束后处理。所以 Enter 一定能送达，但未必立即出现。

### 必须把文本和 Enter 拆成两次 send-keys

`tmux send-keys -t "$SESSION" "$MESSAGE" Enter`（同一条命令）在 psmux 下**不可靠**：psmux 几乎同时注入文本和 Enter，Enter 可能在 TUI 消费完文本前到达被吞，消息停在输入框、jsonl 无记录。可靠做法：先单独输入文本，**`sleep 1`**，再单独发 Enter。

```bash
SESSION='gf-pi-hello'
MESSAGE='world'

if ! tmux has-session -t "$SESSION" 2>/dev/null; then
  echo "Session is unavailable: $SESSION"
else
  tmux capture-pane -p -t "$SESSION" -S -100          # 发送前快照

  tmux send-keys -t "$SESSION" "$MESSAGE"            # 1) 先输入文本
  sleep 1                                            #    等 TUI 渲染（不要省略）
  tmux send-keys -t "$SESSION" Enter                 # 2) 再单独提交
  sleep 5                                            #    等模型开始回复
  tmux capture-pane -p -t "$SESSION" -S -150
fi
```

- 不要写合并的 `send-keys "$MESSAGE" Enter`；必须分两次，中间 `sleep 1`。
- 输入框可能有残留文本时，先 `send-keys C-c` 清空再输入更稳。
- 不要模拟粘贴多行文本；单行一次提交。多行改用启动参数或拆成多条。

### 如何判断消息是否真正送达

Enter 已按、输入框清空 **不等于**消息已提交（模型 Working 时消息排队，屏幕不立即显示）。看**隔离目录里的 jsonl**，而非屏幕：

```bash
SESSION_DIR='C:\Users\darcy\AppData\Local\Temp\gf-pi-xxxxxx'   # 与启动时同一个隔离目录
rg '"role":"user"' "$SESSION_DIR" | tail -5
```

（对目录用 `rg` 递归搜索其中所有 `*.jsonl`，避免 glob `*.jsonl` 在 Windows 路径下展开成 `/*.jsonl` 报无关错误。）

- 看到新增 `"role":"user"` 且 `content` 是该消息，才算送达。
- jsonl 只有旧消息、输入框已清空：消息在排队——继续轮询，不要重发。
- jsonl 只有旧消息、输入框还停着该文本：Enter 被吞——`C-c` 清空后重试拆开的两次 send-keys。
- 状态未知时不要自动重发，避免重复请求。

### 观察回复

- 用 `-S -100` 或更大负数读滚动历史；不要只看屏幕底部。
- 发送成功不等于模型已回复。等待后重新捕获，必要时每 5–10 秒轮询。

连续观察用带会话检查和次数上限的轮询（gfsh 无 `break`，用标志位门控）：

```bash
SESSION='gf-pi-hello'

done=0
for attempt in 1 2 3 4 5 6; do
  if [ "$done" -eq 0 ]; then
    if ! tmux has-session -t "$SESSION" 2>/dev/null; then
      echo "Session disappeared while waiting: $SESSION"
      done=1
    else
      echo "--- poll $attempt ---"
      tmux capture-pane -p -t "$SESSION" -S -100
      sleep 5
    fi
  fi
done
```

## 4\. 处理会话消失与 `no server running`

典型错误：`psmux: no server running on ...` 或 `can't find session: ...`。说明**执行当前命令时**目标会话/服务端不可用，不能据此判断之前消息是否送达或回复失败。

### psmux 服务端为什么会被清理

psmux 服务端无空闲超时，设计为存活到 `kill-server` 或系统重启。但注意：**杀掉最后一个会话后，空服务端会随之退出**（实测 `kill-session` 掉最后一个会话后 `list-sessions` 立即报 no server running）。保留至少一个会话是维持服务端的前提。`no server running` 几乎都不是 psmux 超时/崩溃，而是被**外部终止**或**会话被清空**：

- gfsh 为每次工具调用执行命令，调用结束回收相关后代进程（Windows Job 连坐）。
- 前台 `psmux new-session -d`/`start-server` 的服务端随调用结束被终止。
- **`&` 后台启动 new-session** 是本环境实测最可靠的方式（见第 2 节）。
- 这是 harness 与 psmux 在进程生命周期上的不兼容，非 psmux bug，无法仅靠 psmux 配置根除。

### 如何确认是不是这种清理

看 psmux 状态目录 `~/.psmux`（实测布局，会话名记为 `<S>`）：

- 顶层每会话一组 `<S>.key`/`<S>.pid`/`<S>.port`/`<S>.sid`（如 `gf-pi-glm.key`），这才是会话在册记录；另有 `__warm__.*` 一组预热服务端文件及 `.registry_sweep`、`next_session_id` 等内部杂项文件（均可忽略）。
- `instances/`、`killed/` 各含一个 `default-0000000000000000`（内为数值 id），**不**按会话名分文件，不能用它查某个具名会话是否存在。
- `servers/<pid>` 按 server pid 分目录。
- 没有 `crash.log`/`server-startup.log`；psmux 自身崩溃会另有现象，本环境下未观察到崩溃日志文件。

### 处理步骤

1. `tmux list-sessions` 确认当前状态；记录该命令自身的错误。
2. 会话仍在：直接捕获输出，不要重建或重发。
3. 会话消失：先查隔离目录 jsonl，判断最后一条消息是否落盘。**已落盘**就用 `--continue --session-dir <隔离目录>` 恢复，不要重发；**未落盘**才重发。
4. 检查最后一份快照是否显示进程退出、错误或仍停在输入框的未提交文本。
5. 状态未知时不要自动重发，避免重复请求。
6. 重启并继续**同一子对话**时，用启动时保存的隔离 `--session-dir` 恢复，不要裸用 `gf pi --continue`，仍用 `&` 启动：

```bash
SESSION='gf-pi-hello'
SESSION_DIR='C:\Users\darcy\AppData\Local\Temp\gf-pi-xxxxxx'   # 与启动时同一个隔离目录

if tmux has-session -t "$SESSION" 2>/dev/null; then
  echo "Session already exists: $SESSION"
else
  psmux.exe new-session -d -s "$SESSION" -- gf pi --continue --session-dir "$SESSION_DIR" world &
fi
sleep 6
tmux has-session -t "$SESSION" 2>/dev/null && \
  tmux capture-pane -p -t "$SESSION" -S -150
```

### 关于 `--continue` 的恢复目标

`--continue` 恢复"会话目录内文件名字典序最大的 `*.jsonl`"，**不**一定是被清掉的那轮子对话。外层 agent 与子 `gf pi` 同 cwd 时外层对话常是"最大"的，裸 `gf pi --continue` 会恢复外层对话。始终带 `--session-dir` 指向隔离目录。

- `--continue <message>`：仅在需把该消息作为恢复后的下一条用户消息时才附加；只想查看旧会话不要附加。
- 多个历史会话里挑选用 `gf pi --resume`，或 `--session-file <path>`。
- `--continue` 恢复 gfcode 对话记录，不会恢复已退出的 tmux 服务端。

即便用 `&`，服务端仍可能被宿主/harness 偶发清理。保留 gfcode 会话（隔离目录 jsonl）用于恢复，并说明无法保证会话持续存活。不要承诺会话仍在，除非刚通过 `has-session` 验证。

## 5\. 汇报与清理

汇报时包含：实际使用的 tmux 会话名；已提交的用户消息及每条是否已确认落盘（用 jsonl 核对）；从 `capture-pane` 观察到的关键输出；当前会话状态及是否发生过退出或恢复。

仅在用户要求或任务完成后确需清理时，删除本任务创建的会话：

```bash
SESSION='gf-pi-hello'
if tmux has-session -t "$SESSION" 2>/dev/null; then
  tmux kill-session -t "$SESSION"
fi
```

保留会话时，可提供人工连接命令：

```bash
tmux attach -t gf-pi-hello
```
