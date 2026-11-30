;; pi-log-cli-error!
;; CLI 未捕获异常日志：提取发生位置、报错代码与堆栈并落盘，返回格式化后的简要错误文本。
;;
;; 语法
;; ----
;; (pi-log-cli-error! tag info)
;;
;; 参数
;; ----
;; tag : symbol?
;; 异常类型标签。
;;
;; info : any
;; 异常附加信息。
;;
;; 返回值
;; ----
;; string?
;; 格式化后的简要错误文本。

(import (liii check)
  (liii string)
  (liii path)
  (liii tempfile)
  (liii pi ai log)
) ;import

(check-set-mode! 'report-failed)

(define *base* (make-temp-dir "gf-pi-log-cli-error-" ""))
(define *dir* (path-join (path *base*) "logs"))
(pi-log-init! *dir*)
(define *log-file* (pi-log-file-path))

;; 1. 返回格式化后的简要错误文本
(let ((msg (pi-log-cli-error! 'type-error '("test type error"))))
  (check-true (string? msg))
  (check-true (string-contains? msg "test type error"))
) ;let

;; 2. 检查日志文件中包含 cli-error 和 [ERROR]
(let ((log-text (path-read-text *log-file*)))
  (check-true (string-contains? log-text "[ERROR]"))
  (check-true (string-contains? log-text "cli-error:"))
  (check-true (string-contains? log-text "Stack trace:"))
) ;let

(pi-log-reset!)
(path-unlink *log-file*)
(path-rmdir *dir*)
(path-rmdir (path *base*))

(check-report)
