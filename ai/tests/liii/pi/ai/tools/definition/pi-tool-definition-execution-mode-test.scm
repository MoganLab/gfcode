;; pi-tool-definition-execution-mode
;; 获取工具定义的执行模式覆盖字段。
;;
;; 语法
;; ----
;; (pi-tool-definition-execution-mode def)
;;
;; 参数
;; ----
;; def : pi-tool-definition?，工具定义 record。
;;
;; 返回值
;; ----
;; 'sequential 或 #f。默认 #f（跟随全局配置）；
;; 'sequential 表示所在批次整批串行。

(import (liii check) (liii pi ai tools definition))

(check-set-mode! 'report-failed)

(define base-def (pi-tool-definition "t" "d" '() (lambda args "ok")))

;; 1. 默认 #f
(check (pi-tool-definition-execution-mode base-def) => #f)

;; 2. 位置参数指定
(check (pi-tool-definition-execution-mode (pi-tool-definition "t" "d" '() (lambda args "ok") "" '() 'sequential)
       ) ;pi-tool-definition-execution-mode
  =>
  'sequential
) ;check

;; 3. 关键字参数指定
(check (pi-tool-definition-execution-mode (pi-tool-definition "t" "d" '() (lambda args "ok") :execution-mode 'sequential)
       ) ;pi-tool-definition-execution-mode
  =>
  'sequential
) ;check

(check-report)
