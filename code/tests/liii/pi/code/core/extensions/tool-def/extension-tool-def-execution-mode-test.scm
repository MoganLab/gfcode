;; extension-tool-def-execution-mode
;; 获取扩展工具定义的执行模式覆盖字段。
;;
;; 语法
;; ----
;; (extension-tool-def-execution-mode def)
;;
;; 参数
;; ----
;; def : extension-tool-def?，扩展工具定义 record。
;;
;; 返回值
;; ----
;; 'sequential 或 #f。默认 #f（跟随全局配置）；
;; 'sequential 表示所在批次整批串行。

(import (liii check) (liii pi code core extensions tool-def))

(check-set-mode! 'report-failed)

;; 1. 默认 #f
(check (extension-tool-def-execution-mode (make-extension-tool-def "t" "d" '() (lambda args "ok"))
       ) ;extension-tool-def-execution-mode
  =>
  #f
) ;check

;; 2. 位置参数指定
(check (extension-tool-def-execution-mode (make-extension-tool-def "t" "d" '() (lambda args "ok") "" '() #f 'sequential)
       ) ;extension-tool-def-execution-mode
  =>
  'sequential
) ;check

;; 3. 关键字参数指定
(check (extension-tool-def-execution-mode (make-extension-tool-def "t"
                                            "d"
                                            '()
                                            (lambda args "ok")
                                            :execution-mode 'sequential
                                          ) ;make-extension-tool-def
       ) ;extension-tool-def-execution-mode
  =>
  'sequential
) ;check

(check-report)
