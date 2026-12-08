;; call-with-exit-boundary
;; shell 边界：捕获 gfsh-exit 异常并返回其携带的退出码。
;;
;; 语法
;; ----
;; (call-with-exit-boundary thunk)
;;
;; 参数
;; ----
;; thunk : procedure?
;; 无参过程，代表一个 shell 边界内要执行的全部命令。
;;
;; 返回值
;; -----
;; any
;; 触发 exit 时返回异常携带的退出码（integer?）；未触发 exit 时返回 thunk 的
;; 返回值；非 gfsh-exit 的异常不被捕获，继续向外抛出。

(import (scheme base) (scheme write) (liii check) (liii gfsh exit))

(check-set-mode! 'report-failed)

;; 未触发 exit：透传 thunk 的返回值
(check (call-with-exit-boundary (lambda () 0)) => 0)
(check (call-with-exit-boundary (lambda () 'ok)) => 'ok)
(check (call-with-exit-boundary (lambda () "str")) => "str")

;; 触发 exit：返回异常携带的退出码
(check (call-with-exit-boundary (lambda () (error 'gfsh-exit 0))) => 0)
(check (call-with-exit-boundary (lambda () (error 'gfsh-exit 42))) => 42)
(check (call-with-exit-boundary (lambda () (error 'gfsh-exit 255))) => 255)

;; eval-exit 抛出的异常同样被边界接住（退出码语义对齐 bash）
(check (call-with-exit-boundary (lambda () (eval-exit '()))) => 0)
(check
  (call-with-exit-boundary (lambda () (eval-exit '("42"))))
  =>
  42
) ;check
(check
  (call-with-exit-boundary (lambda () (eval-exit '("256"))))
  =>
  0
) ;check
(check
  (call-with-exit-boundary (lambda () (eval-exit '("257"))))
  =>
  1
) ;check
(check
  (call-with-exit-boundary (lambda () (eval-exit '("-1"))))
  =>
  255
) ;check

;; exit 之后的后续表达式不执行（立即终止当前边界）
(check
  (call-with-exit-boundary (lambda () (eval-exit '("5")) 'unreachable))
  =>
  5
) ;check

;; 边界隔离：内层边界先接住 exit，外层继续执行
(check
  (call-with-exit-boundary
    (lambda () (call-with-exit-boundary (lambda () (eval-exit '("42")))) 'after)
  ) ;call-with-exit-boundary
  =>
  'after
) ;check

;; 其它异常不被吞掉，继续向外抛出
(check-catch 'other-error
  (call-with-exit-boundary (lambda () (error 'other-error 1)))
) ;check-catch

(check-report)
