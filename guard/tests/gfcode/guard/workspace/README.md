# (gfcode guard workspace)：额外工作区

`(gfcode guard workspace)` 承载 `gf pi -w/--add-dir` 追加的额外工作区目录。`outside-workspace`（`pathPrefixNegate`）规则把主 cwd 与所有 extra workspace 目录都视为“工作区内”：写目标在任一目录内即放行，都不在才阻断。

## 1. 状态与作用域

```scheme
(sh-guard-extra-workspaces)                 ; => 当前绑定的目录列表（默认 '()）
(sh-guard-with-extra-workspaces dirs thunk) ; parameterize 作用域，异常也恢复
```

动态参数默认空；`sh-guard-with-extra-workspaces` 在 `thunk` 期间绑定 `dirs`，返回 `thunk` 的返回值，`thunk` 抛异常时异常继续上抛、绑定仍然恢复。嵌套时内层覆盖外层。

## 2. 与判定的关系

`(gfcode guard policy)` 在 `prepare-rule` 阶段读取当前 extra workspace 列表，解析为前缀路径（物理解析在 filter 谓词之外完成，避免谓词内捕获异常导致进程静默退出）。`matches-path?` 对 negate 规则把“在主前缀或任一 extra 前缀内”都算工作区内。

`pathPrefix` 支持 `@workspace` 记号，等价于 `.`（主 cwd）。

## 3. 安全边界

- extra workspace 只放宽“工作区内”的判定范围，不改变 fail-closed 语义：写目标无法物理解析时 block 规则仍命中。
- 绑定是进程级动态参数，作用域结束后恢复；宿主用 `sh-guard-with-extra-workspaces` 保证恢复。


## 补充说明（源码注释迁移）

- 把当前 extra workspace 目录用 `resolve-fn` 解析为前缀列表（过滤非字符串）。`resolve-fn` 由 policy 传入（物理解析在 filter 谓词之外完成）。
