# (liii pi code core tools mutation-queue) 模块函数索引

提供同文件 write/edit 修改的批次内互斥队列。

```scheme
(import (liii pi code core tools mutation-queue))
```

## 设计

### 解决的问题

工具批次并行执行时，同批次内针对同一文件的 write/edit 必须严格按源顺序
落盘，否则并行会破坏「后写覆盖先写」的串行语义（例如 write 内容 A 后
edit A→B，乱序执行会让 edit 找不到 A 或 write 把 B 覆盖回 A）。本库把
「同 key 按登记顺序放行」的排队协议抽成独立对象，供并行执行器
（parallel.scm 的 runner）消费；不同 key（不同文件）互不阻塞。

### 数据结构

两层结构：队列对象（record）持有一个 `(key . tokens)` 关联表，每个 key
对应一条 FIFO 链表（普通 Scheme list，尾部追加）：

```
queue ── entries: ((key . tokens) ...)
│
├── "c:/proj/foo.txt" . (tok1 tok2 tok3)   ← 队首 tok1 持有执行权
└── "c:/proj/bar.txt" . (tok4)
```

- **queue**：`pi-make-file-mutation-queue` 创建，每批次一个，无全局状态；
  批次结束丢弃对象即整体清理，批次间天然隔离。
- **token**：纯身份对象（opaque identity），record 仅含 `queue` 与 `key`
  两字段，实例天然 `eq?` 唯一。token 反向持有队列引用（共享指针，非
  拷贝），因此 `ready?` / `release!` 只需 token 单参数。详见下节。
- **key**：`pi-file-mutation-key` 生成的归一化路径字符串，**只含路径，
  不含工具名**。互斥粒度是文件：同批次的 write foo.txt 与 edit foo.txt
  必须得到同一个 key 才能排进同一条队列（若掺入工具名会各排各队、
  同时放行，恰好破坏要防的竞态）。「是否 mutation 工具」（name ∈
  {write, edit}）的判定在调用方 runner 层完成，不在本库内。key 基于
  `pi-resolve-path`（与 write/edit 实际落盘的路径判定同一实现）：
  解析已存在前缀的物理路径（POSIX 上含符号链接解析，会触碰文件
  系统）+ 词法折叠剩余段，目标文件可以不存在（write 新建场景）；
  折叠 `.`/`..`、展开 `~`；Windows 统一 `/` 分隔符并转小写。

### token 只是身份，语义解释在调用方

token 不携带工具名、参数、内容，也没有序号/时间戳；顺序由链表位置
隐式表达，`key` 字段只是「去哪个队伍问队首」的路由信息。整个协议对
token 只有三件事：`acquire!` 发身份（排队尾）、`ready?` 问是否队首
（唯一查询，`eq?` 判定）、`release!` 注销身份（退场）。队列本质上是一个
**按 key 分组的身份排序器**，不理解任何业务含义。

「是哪个工具、做什么事」由 runner 的 slot 层维护：slot 同时持有工具
调用条目（entry）与 token（job），一一对应：

```
slot-1: entry=(write foo "A"), job=tok1
slot-2: entry=(edit  foo A→B), job=tok2
                    │
                    ▼ 队列只看到
        "foo.txt" . (tok1 tok2)
```

runner 遍历自己的 slots，拿 slot 里的 token 问 `ready?`，就绪则执行同
slot 里的 entry——**token 是号码牌，slot 是拿着号码牌的人**；队列只管
叫号，认人是 runner 的事。这层分离使库保持纯粹（单测用任意字符串假
key 即可全覆盖，不需构造工具调用），排序只依赖登记顺序，由 runner
按源顺序准备保证。

另注意两层容量关系：每个 key 在关联表中**始终只有 1 个 entry**
（`%set-queue-tokens!` 先滤旧 entry 再挂新 entry，key 无重复）；但 entry
里的 token 链表长度在准备阶段一次性登记后可 ≥ 2（同文件多个
write/edit 同时在队），随逐个 release 缩短，缩到空时 entry 移除。

### 协议与性质

1. **生命周期对应**：`acquire!` 入队 = 计划执行（准备阶段按源顺序登记，
   尚未碰文件）；队首且 `ready?` 为真 = 获准执行（runner 此刻才真正调
   write/edit，执行期间 token 仍在队中占位）；`release!` 出队 = 归还
   执行权（正常完成，**或中止/失败后放弃执行**），下一个自动就绪。
   放弃也必须释放，否则同 key 后续条目永久等待（队列死锁）。
2. **协作式互斥，不是真锁**：效果等价于文件粒度的「锁」（队首执行期间
   占住该路径），但本库只是执行权登记簿，不拦截任何 IO：若调用方绕过
   `ready?` 直接写文件，队列无法阻止。强制力在 runner 的自律协议里：
   执行前必问 `ready?`，不 ready 绝不碰文件；落定/清理路径必 `release!`
   （dynamic-wind + catch 保证）。
3. **非阻塞**：`ready?` 是纯查询，没有锁/等待原语；「等待」由外部 runner
   的轮询循环实现（不 ready 就跳过，下轮再看），与单线程事件循环模型匹配。
4. **幂等释放**：`release!` 用 `eq?` 精确摘除自己的节点，重复释放、释放
   已失效 token 均为 no-op——正常落定与 abort 清理可能都调它，重复释放
   必须安全。
5. **保护范围**：只覆盖批次内经过 runner 排队的 write/edit。bash 命令的
   文件副作用（如 `echo x > foo.txt`）不申请 token、不受管辖；read 不
   排队（读到写一半内容属可接受的弱一致性）。这是设计上接受的限制。
6. **空队列自动收缩**：某 key 的 tokens 清空后，其 entry 从关联表移除。
7. 规模假设：一个批次同文件 pending 写通常 2\~3 个，alist + list 的 O(n)
   足够，换取零额外依赖与可一眼审查的实现。

### 错误行为

`acquire!` 的 queue 非队列对象或 key 非字符串、`ready?` / `release!` 的
token 非 token、`key` 的 raw-path/cwd 非字符串，均抛 `type-error`。

## 函数索引

- `pi-make-file-mutation-queue` - 创建空队列对象，批次间互相隔离
- `pi-file-mutation-key` - 生成绝对、规范化的路径比较键
- `pi-file-mutation-acquire!` - 向队列按顺序登记并返回 token
- `pi-file-mutation-ready?` - 判断 token 是否位于队首
- `pi-file-mutation-release!` - 完成或中止后释放 token
