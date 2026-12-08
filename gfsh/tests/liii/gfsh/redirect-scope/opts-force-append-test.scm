;; opts-force-append
;; 把 opts 里指向文件的流选项改为追加模式。
;;
;; 语法
;; ----
;; (opts-force-append opts)
;;
;; 参数
;; ----
;; opts : list?
;; opts plist。
;;
;; 返回值
;; -----
;; list?
;; 所有指向文件的流选项（:stdout/:stderr）模式改为 append，
;; 其余选项原样保留；纯模式选项（无文件目标）被丢弃。

(import (scheme base) (liii check) (liii gfsh opts) (liii gfsh redirect-scope))

(check-set-mode! 'report-failed)

;; 文件目标的模式改为 append（在原 :stdout-mode 前插入 append，opts-ref 取 append）
(check (opts-ref (opts-force-append '(:stdout "f" :stdout-mode truncate)) :stdout-mode)
  =>
  'append
) ;check

;; 多个文件目标都改 append
(check (opts-ref (opts-force-append '(:stdout "o"
                                       :stdout-mode truncate
                                       :stderr      "e"
                                       :stderr-mode truncate)
                 ) ;opts-force-append
         :stderr-mode
       ) ;opts-ref
  =>
  'append
) ;check

;; 符号目标被丢弃，其后的纯模式选项保留（opts-mode-key 非 :stdout/:stderr 走 else）
(check (opts-force-append '(:stdout discard :stdout-mode truncate))
  =>
  '(:stdout-mode truncate)
) ;check

;; 非模式键选项原样保留
(check (opts-force-append '(:timeout 10)) => '(:timeout 10))

;; 参数个数错误
(check-catch 'wrong-number-of-args (opts-force-append))
(check-catch 'wrong-number-of-args (opts-force-append '() #f))

(check-report)
