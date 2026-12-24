# (gfcode app interactive common) 模块函数索引

`(gfcode app interactive common)` 提供交互模式公共辅助函数与 Git 分支监控。

使用时导入：

```scheme
(import (gfcode app interactive common))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- 在 dir 下找 .git：目录 → 普通仓库；文件 → 读首行 "gitdir: <path>"
- 解析 worktree/submodule 的 gitdir（相对路径相对 dir 解析）。
- 返回 gitdir 字符串路径，无法识别时返回 #f
- 从 cwd 向上逐级查找 .git，到根仍未找到返回 #f
- 检测当前工作区所在的 git 分支名称，探测失败时返回 #f。
- 纯文件读取（detect-git-dir + 读 HEAD），零子进程，毫秒级：
- 启动首帧 footer 与 branch\_changed 事件路径同一套解析逻辑
- 检测当前工作区 .git 目录的绝对路径（含 worktree 等非 .git 子目录场景），
- 探测失败（非 git 仓库 / .git 文件无法解析）时返回 #f。
- 与 git rev-parse --absolute-git-dir 的差异：不支持 GIT\_DIR 环境
- 变量与 bare repo（返回 #f，纯装饰性降级）
- 直接读 <git-dir>/HEAD 文件解析当前分支（零子进程）：
- "ref: refs/heads/<branch>" → branch；detached HEAD（40 位 hex）→ #f。
- 用于 branch\_changed 事件路径：CI 上子进程与后台 watcher 并发时
- 存在退出竞态（tb\_process\_wait 无界等待），事件路径不跑子进程
- 分支监听回调：在 (liii go) worker 的独立 s7 会话内执行！
- 源码经 procedure-source 序列化后 worker 会话 eval 重建，因此：
- 1. 自由符号只能是 (scheme base) 与 (liii go)/(liii fs-watch) 的导出绑定，
- 不能引用本库辅助函数（如 string-contains?）或闭包捕获主会话对象；
- 2. ctx 为可序列化值 (list event-chan git-dir)，channel 由 C 层共享。
- 事件过滤：git checkout 走 HEAD.lock→HEAD 的 rename（moved 看 dest），
- 原地改写 HEAD 是 modified（看 path）；macOS kqueue 后端只有目录级事件
- （path 即监听目录本身），无法按文件过滤，直接放行。
- 消息形态为 (branch\_changed git-dir) 列表，与 event-chan 其余事件语法
- 一致（主会话以 (case (car ev) ...) 分发）；携带 git-dir 使主会话
- 能直接读 HEAD 文件而不必跑子进程；
- chan-send! 超时/异常由 fs-watch-dispatch! 统一吞掉，不会拖垮监听泵
- 创建分支切换监听器：监听 git-dir 目录，HEAD 相关变更时 worker 回调
- 经 channel 向 ch 发送 'branch\_changed 信号，由主会话事件轮询消费。
- git-dir 非法或启动失败时返回 #f（非 git 仓库等场景优雅降级）
- 停止分支监听（幂等，容忍 #f 与异常）；C 层 watcher 撤销后
- 后台泵收到 stopped 自行退出；返回 #t 表示实际执行了 stop
- 从关键字参数列表中取出 key 对应的值，取不到时返回 default
