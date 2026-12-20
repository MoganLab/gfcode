# (gfcode app interactive plan-constants)

plan-mode 跨域共享常量。

- `plan-replan-arg` 执行回看“暂停”后作为 `/plan` 正文提交的哨兵字符串，plan-mode lifecycle 据此识别重新规划意图。放在 app 域使 plan 域（依赖 app）与 app 域共用同一份定义。
