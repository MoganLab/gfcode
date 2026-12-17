# (liii gfsh eval bg-log) 后台任务落盘与登记

`sh-bg` 驻留特性 PR-1 的落盘层：日志路径分配与 jobs.json 登记。

## 设计背景

职责拆分：**日志归 shell** —— `~/.gf/shell/jobs/<YYYYMMDD>/<id>.log` 是 gfsh
的行为产物，与 agent 无关，裸用 `gf sh` 同样落这里；**登记归 session** ——
`<session-dir>/jobs.json` 由环境变量 `GF_SESSION_DIR` 注入（agent 在会话启动
时设置），保证每个 session 的登记表唯一，会话退出只清理本 session 登记的
进程；无 session 上下文时兜底 `~/.gf/shell/jobs/jobs.json`，手动清理入口总能
找到孤儿。

id 优先用子进程 pid；登记记录 pid、启动时间戳（防 pid 复用误杀）、argv、
日志路径与可读命令名（bash 文本，供退出清理展示）。所有落盘/登记错误静默
降级（返回 `#f`），不影响后台派生本身。

## 函数分类索引

- `bg-jobs-root` - shell 域 jobs 根目录（`~/.gf/shell/jobs`）
- `bg-alloc-log` - 分配日志路径并确保日期目录存在（同名防碰撞）
- `bg-jobs-file` - 登记表路径（session 目录优先，shell 域兜底）
- `bg-register-job!` - 追加登记条目 `#(pid started argv log cmd)`

## 使用时导入

```scheme
(import (liii gfsh eval bg-log))
```
