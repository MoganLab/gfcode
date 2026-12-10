;; sh-guard-decide-invocations
;; grep 白名单策略：默认 block grep，仅放行不含 -r/-R/--recursive 的 grep。
;;
;; 语法
;; ----
;; (sh-guard-decide-invocations invocations policy [cwd])
;;
;; 参数
;; ----
;; invocations : list?
;; sh-guard-walk 返回的命令调用列表。
;;
;; policy : sh-guard-policy?
;; 已加载的策略记录。
;;
;; opt-cwd : string?
;; 可选工作目录，缺省为 "."。
;;
;; 返回值
;; ----
;; sh-guard-decision?
;; 无命中时 allow；命中时最高优先级生效，同优先级 block 覆盖 allow。
;;
;; 本用例同时验证 has-option? 集群分支（>= 2）：单字符短选项 -r 能命中
;; -rn/-nr/-rni 等集群，而 -n/-ni/-in 等不含 r 的集群、管道 grep、动态参数
;; grep 不被误伤。

(import (scheme base)
  (liii check)
  (liii gfsh parser)
  (liii json)
  (gfcode guard config)
  (gfcode guard policy)
  (gfcode guard types)
  (gfcode guard walker)
) ;import
(check-set-mode! 'report-failed)

(define (policy-from-json text)
  (sh-guard-parse-policy (string->json text))
) ;define

(define (decide text policy)
  (sh-guard-decide-invocations (sh-guard-walk (bash->sh-stem text)) policy)
) ;define

(define (effect decision)
  (sh-guard-decision-effect decision)
) ;define

;; 默认 block grep，仅不含递归选项的 grep 由 allow(10) 放行。

(define grep-whitelist
  (policy-from-json "{\"rules\":[{\"id\":\"allow-grep-nonrecursive\",\"effect\":\"allow\",\"priority\":10,\"command\":\"grep\",\"forbiddenOptions\":[\"-r\",\"-R\",\"--recursive\"],\"dynamicArgs\":\"block\"},{\"id\":\"block-grep\",\"effect\":\"block\",\"command\":\"grep\",\"reason\":\"recursive blocked\"}]}"
  ) ;policy-from-json
) ;define

;; 非递归 grep：allow(10) 压过 block(0) -> 放行。

(check (effect (decide "grep hello file.txt" grep-whitelist)) => 'allow)
(check (effect (decide "grep -n hello file.txt" grep-whitelist)) => 'allow)
(check (effect (decide "ls | grep probe" grep-whitelist)) => 'allow)
(check (effect (decide "echo x | grep rec" grep-whitelist)) => 'allow)
(check (effect (decide "grep $PAT file.txt" grep-whitelist)) => 'allow)

;; 递归选项：allow 规则 forbiddenOptions 命中使其不匹配，仅 block 命中 -> 拦截。

(check (effect (decide "grep -r hello dir" grep-whitelist)) => 'block)
(check (effect (decide "grep -R hello dir" grep-whitelist)) => 'block)
(check (effect (decide "grep --recursive hello dir" grep-whitelist)) => 'block)

;; 集群短选项 -rn/-nr/-rni/-Rn 含 r/R，forbiddenOptions 命中 -> 拦截。

(check (effect (decide "grep -rn hello dir" grep-whitelist)) => 'block)
(check (effect (decide "grep -nr hello dir" grep-whitelist)) => 'block)
(check (effect (decide "grep -rni hello dir" grep-whitelist)) => 'block)
(check (effect (decide "grep -Rn hello dir" grep-whitelist)) => 'block)

;; -n/-i 集群不含 r，allow 规则仍命中 -> 放行（不误伤）。

(check (effect (decide "grep -ni hello file.txt" grep-whitelist)) => 'allow)
(check (effect (decide "grep -in hello file.txt" grep-whitelist)) => 'allow)

;; 非 grep 命令不受这两条规则影响。

(check (effect (decide "ls -r" grep-whitelist)) => 'allow)

;; 命令链里有一条递归 grep 即应整体 block：优先级只在单条 invocation 内部比较，
;; 跨 invocation 任一 block 生效。以下三条覆盖 | / && / ; 三种连接符，且递归
;; 命令分别位于链首、链首、链尾，防止高优先级 allow 掩盖 block。

;; 管道：前段 grep -r 是 block(0)，后段 grep 是 allow(10)，整体 block。
(check (effect (decide "grep -r foo . | grep bar" grep-whitelist)) => 'block)
;; && 链首：grep -r foo . 是 block(0)，grep foo b.txt 是 allow(10)，整体 block。
(check (effect (decide "grep -r foo . && grep foo b.txt" grep-whitelist))
  =>
  'block
) ;check
;; ; 链尾：grep (无参) 不匹配，grep -r foo . 是 block(0)，整体 block。
(check (effect (decide "grep ; grep -r foo ." grep-whitelist)) => 'block)
;; 反向验证：链中两条均非递归时仍放行（无误伤）。
(check (effect (decide "grep foo a.txt | grep bar" grep-whitelist)) => 'allow)
(check (effect (decide "grep foo a.txt && grep bar b.txt" grep-whitelist))
  =>
  'allow
) ;check

(check-report)
