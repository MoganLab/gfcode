# (liii pi agent tools-parallel) 模块函数索引

`(liii pi agent tools-parallel)` 是并行执行段与第一阶段批次分发协议
（#1424 part1，PR #240）的桥接层：分发器（`(liii pi agent tools)` 的
`%run-batch-parallel`）把 preflight 产出的条目交给本模块，本模块决定
用注入的并行执行器还是父进程内顺序回退来执行。

导出的 `pi-run-entries-parallel` 是分发器组合用的接口（供
`(liii pi agent tools)` 调用）；库内部的 `run-with-runner` /
`run-entries-inline` 不导出（本库不用 % 前缀）。本模块不依赖 code 域：
agent 单测用 fake runner 即可覆盖桥接协议，真实执行器（子进程并行）
由 code 域经配置注入。

使用时导入：

```scheme
(import (liii pi agent tools-parallel))
```

## 函数分类索引

### 执行段编排

- `pi-run-entries-parallel` - 按配置分流：注入 runner 走并行桥接，否则顺序回退

## runner 协议（对并行执行器的契约）

配置键 `'parallel-runner`（经 `pi-cfg-ref` 读取）注入的执行器须为
五参数过程：

```scheme
(runner ready-entries   ; 仅 state 为 ready 的条目，源顺序
        exec-opts       ; (lambda (entry) ...) → 执行器 opts（%exec-opts 组装）
        emit            ; 事件派发过程，原样透传
        settle          ; (lambda (entry outcome) ...) → (tool-msg . term?)
        timeout)        ; 秒，原样透传
;; 返回值：settled 结果列表，与传入 ready-entries 一一对应、同序
;; 返回值不是 proper list 或数量不一致时，抛出 pi-runner-protocol-error
```

协议要点：

- **runner 只见 ready 条目**：blocked/skipped 已在 preflight 预落定
  （含 end 事件），桥接层过滤后交给 runner，绝不二次执行；回填时
  ready 位置用 runner 结果，其余位置复用 `entry 'settled`，整批仍按
  assistant 源顺序返回。
- **settle 封装落定段**：闭包内是 `%settle-ready-outcome`（tools-exec
  的内部段函数，沿用该库 % 惯例），
  保证 runner 路径与顺序回退的 end 事件/扩展桥完全一致；runner 只需
  在每条命令落定时调用 settle，无需复制事件逻辑。
- **exec-opts 回调**：封装 `%exec-opts`，返回工具执行器 opts。
  默认 runner 使用 `%execute-ready-entry` 直接执行，并注入批次 cwd
  快照，因此不调用该回调；自定义 runner 可取 opts 后自行 apply
  执行器。参数名是 `exec-opts`，不要误当作直接执行 entry 的回调。
- **未注入或非过程**：走 `run-entries-inline` 顺序回退（父进程内
  逐个执行 + abort 预检），行为与第一阶段完全等价，供不依赖 code 域
  的 agent 单元测试使用。

行为验证：本目录 `pi-run-entries-parallel-test.scm`（fake runner 协议）；
批次级事件顺序与 abort 语义见 `agent/tests/liii/pi/agent/tools/` 下的
`pi-batch-parallel-dispatch-test.scm` / `pi-batch-parallel-abort-test.scm`。
