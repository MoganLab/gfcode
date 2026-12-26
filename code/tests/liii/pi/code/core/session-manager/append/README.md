# (liii pi code core session-manager append)

会话 JSONL 的**写入层**：把一条条目安全地追加到会话文件末尾，并回答「文件里最后一条记录的 id 是什么」。

```scheme
(import (liii pi code core session-manager append))
```

> 本文只讲**模型、选型与保证**。逐函数的签名与参数以 `gf doc` 为准——实现会变，这里不重复代码细节。

## 会话文件模型

一个会话是一个 `.jsonl` 文件，一行一条 JSON 记录：

```jsonl
{"type":"session","version":3,"id":"sess-1","timestamp":"…","cwd":"/project"}
{"type":"message","id":"m1","parentId":null,"timestamp":"…","message":{"role":"user","content":"hi"}}
{"type":"custom","id":"c1","parentId":"m1","timestamp":"…","customType":"plan","data":"private"}
```

三条约定贯穿整个模块：

1. **首行是会话头**（`type: "session"`）。它标识文件本身，不属于条目树，**不能当作父条目**。
2. **条目靠 `parentId` 串成树**：`null` 表示根；读回时按「活动叶」回放出一条链。
3. **一条记录必须独占一行**。末行缺换行时直接追加，两条记录会粘成一行，产生 `parentId` 悬空的孤儿条目——`append-session-entry-at-leaf!` 负责守住这条边界。

## 该用哪个函数

| 你想做的事 | 用 |
| --- | --- |
| 追加一条属于某个父条目的记录 | `append-session-entry-at-leaf!`（推荐入口） |
| 把已经序列化好的 JSON 文本原样落盘 | `append-session-entry!` |
| 记录模型 / 思考等级等状态变更，父条目取文件末条 | `append-session-state-entry!` |
| 取文件末条记录的 id 当 `parentId` | `find-last-session-message-id` |

三个写入函数的区别在于**替你做了多少事**：底层函数只管字节；叶节点入口管校验与记录边界；状态条目入口再替你生成 id、`parentId` 与时间戳。

## `append-session-entry-at-leaf!` — 推荐入口

在**调用方指定的父条目**下写入一条新记录，不从文件末行猜测活动叶。返回新条目 id，可直接作为下一条的父条目。

```scheme
(define (build id parent ts)
  (pi-session-message-entry id parent ts (pi-user-message "hi")))

;; file 的首行必须已经是会话头
(define root (append-session-entry-at-leaf! file #f build))    ; 根条目，parentId 落盘为 null
(define m1   (append-session-entry-at-leaf! file root build))  ; 以 root 为父
```

`build` 形如 `(lambda (id parent timestamp) entry)`：id 与时间戳由本函数生成，调用方只负责用它们构造条目。

写入前它会确认下列各项，**任何一项不满足都不会改动文件**：

| 检查 | 不满足时 |
| --- | --- |
| `verified-leaf?` 是布尔 | `type-error` |
| `leaf` 是 `#f` 或非空字符串 | `value-error` |
| 会话文件存在且至少有一条记录 | `value-error` |
| 未校验模式下，`leaf` 确实在文件中且不是会话头 | `value-error` |
| 构造出的条目 `id` / `parentId` 与传入一致 | `value-error` |

要点：

- **失败不落盘**：以上检查与条目构造都发生在写文件之前，构造器抛异常时文件字节不变。
- **空文件一律拒绝**（校验模式也不例外）：否则首条记录不是会话头，会话 id 之后读不出来。
- **校验模式不查父条目**：`verified-leaf?` 为 `#t` 时，文件里不存在的 `leaf` 也会落盘，责任在调用方。
- **记录边界**：需要补换行时，前导换行与条目在同一次写入中完成，不会拼出空行。
- **无会话模式**：`file` 为 `#f`（`--no-session`）时直接返回 `#f`，不构造条目、不创建文件。

## `append-session-entry!` — 底层字节追加

把一段 JSON 文本追加为一行（文本 + 换行），文件不存在则创建。

- **不解析、不校验**内容。
- **不修记录边界**：文件末行缺换行时，新条目会与上一行粘连。需要边界安全请用叶节点入口。
- 写入失败会退避重试（Windows 上新建文件常被杀毒 / 索引短暂锁住），耗尽抛 `io-error`。
- 路径接受 string 或 path。

## `append-session-state-entry!` — 状态条目

把 `model_change` / `thinking_level_change` 之类的状态变更写成一条记录。

- `sfile` 为 `#f` → 静默返回 `#f`。
- id 与时间戳自动生成；`parentId` 取**文件末条记录**，保证会话文件始终是一条线性链。
- `type` **不做白名单校验**，新增状态类型无需改会话层。
- 业务字段平铺在条目顶层，整条记录整体序列化——值里含引号、反斜杠也不会产生非法 JSON。
- 返回新条目 id；写入失败退避重试，耗尽抛 `io-error`。
- 与叶节点入口不同：它**不校验父条目存在性，也不补换行**。

## `find-last-session-message-id` — 末条记录 id

返回文件中**最后一条带 `id` 的记录**的 id；文件不存在、为空或没有带 `id` 的行时返回 `#f`。空行与无法解析的行会被跳过。

它**不区分 `type`**：会话头、状态、压缩条目同样计入。名字里的 `message` 是历史遗留，实际语义是「文件末条记录的 id」——状态条目入口正是拿它当 `parentId`。

## 批量追加：别让每条都重读整个文件

未校验模式下，每追加一条都要重读并逐行解析整个会话文件：向 N 行的文件追加 M 条是 O(N·M)。同一运行时内连续写入时，用校验模式把成本降到 O(N+M)：

```scheme
;; 首条：校验父条目确实存在，并记下新条目落在第几行
(let* ((row #f)
       (id (append-session-entry-at-leaf! file leaf build #f
             (lambda (count) (set! row count)))))
  ;; 后续：父条目就是上一条返回的新 id，调用方已确认有效
  (append-session-entry-at-leaf! file id build #t #f row))
```

缓存会过期：外部写入者可能已经往文件里追加了记录。此时缓存行号指向的不再是最后一行，本函数**不会**据此补换行（否则会拼出空行），而是回退到按实际末行判断。

## 保证一览

| 保证 | 说明 |
| --- | --- |
| 记录边界 | 新条目独占一行；补换行与条目同一次写入，不产生空行 |
| 失败不落盘 | 校验与构造都在写文件之前，文件字节不变 |
| 父子一致 | 序列化后的 `id` / `parentId` 必须与传入一致，否则拒绝写入 |
| 线性链 | 状态条目的 `parentId` 恒为文件末条记录 |
| 写入容错 | 写入失败退避重试，耗尽抛 `io-error` |
| 无会话模式 | `file` / `sfile` 为 `#f` 时静默返回 `#f` |

会话文件的定位、创建与读取见 `(liii pi code core session-manager)`，它再导出本模块的全部函数。

## 查看函数文档

```bash
gf doc append-session-entry-at-leaf!
gf doc append-session-entry!
gf doc append-session-state-entry!
gf doc find-last-session-message-id
```
