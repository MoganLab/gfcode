;; pi-cfg-ref / pi-cfg-set 的 tool-execution 键
;; <pi-config> 新增 tool-execution 字段：默认 'parallel，可经
;; make-pi-config 关键字与 pi-cfg-set 覆盖，set 不修改原配置。
;;
;; 语法
;; ----
;; (make-pi-config :tool-execution mode)
;; (pi-cfg-ref cfg 'tool-execution)
;; (pi-cfg-set cfg 'tool-execution mode)
;;
;; 参数
;; ----
;; mode : symbol?，'parallel 或 'sequential。
;;
;; 返回值
;; ----
;; pi-cfg-ref 返回模式符号（默认 'parallel）；
;; pi-cfg-set 返回更新后的新配置，原配置不变。

(import (liii check) (liii pi ai config runtime))

(check-set-mode! 'report-failed)

;; 1. 默认 parallel
(check (pi-cfg-ref (make-pi-config) 'tool-execution) => 'parallel)

;; 2. 构造器关键字指定
(check (pi-cfg-ref (make-pi-config :tool-execution 'sequential) 'tool-execution)
  =>
  'sequential
) ;check

;; 3. pi-cfg-set 覆盖且不改原配置
(let* ((cfg (make-pi-config))
       (cfg2 (pi-cfg-set cfg 'tool-execution 'sequential))
      ) ;
  (check (pi-cfg-ref cfg 'tool-execution) => 'parallel)
  (check (pi-cfg-ref cfg2 'tool-execution) => 'sequential)
) ;let*

;; 4. alist 配置形态照常经 extras 读写
(check (pi-cfg-ref '((tool-execution . sequential)) 'tool-execution) => 'sequential)
(check (pi-cfg-ref '() 'tool-execution 'parallel) => 'parallel)

(check-report)