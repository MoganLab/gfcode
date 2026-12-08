;; gfsh-exit-code
;; 从 gfsh-exit 异常的 catch handler 参数中取出退出码。
;;
;; 语法
;; ----
;; (gfsh-exit-code handler-args)
;;
;; 参数
;; ----
;; handler-args : list?
;; s7 catch handler 收到的参数，形如 (tag irritants)，irritants 为 (code)。
;;
;; 返回值
;; -----
;; integer?
;; 异常携带的退出码，即 (car (cadr handler-args))。

(import (scheme base) (scheme write) (liii check) (liii gfsh exit))

(check-set-mode! 'report-failed)

;; 直接构造 handler 参数：(tag (code))
(check (gfsh-exit-code (list 'gfsh-exit (list 0))) => 0)
(check (gfsh-exit-code (list 'gfsh-exit (list 42))) => 42)
(check (gfsh-exit-code (list 'gfsh-exit (list 255))) => 255)

;; 与真实异常配合：error 的 irritants 为 (code)
(check (catch 'gfsh-exit
         (lambda () (error 'gfsh-exit 7))
         (lambda args (gfsh-exit-code args))
       ) ;catch
  =>
  7
) ;check

;; eval-exit 抛出的异常（已 mod 256）同样取得到退出码
(check
  (catch 'gfsh-exit
    (lambda () (eval-exit '("257")))
    (lambda args (gfsh-exit-code args))
  ) ;catch
  =>
  1
) ;check

(check-report)
