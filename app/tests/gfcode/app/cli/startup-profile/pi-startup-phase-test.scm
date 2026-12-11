;; pi-startup-phase
;; TUI 启动阶段计时器：记录 thunk 的墙钟耗时并（开启时）落盘剖析日志。
;;
;; 语法
;; ----
;; (pi-startup-phase name thunk) -> any
;;
;; 参数
;; ----
;; name : string
;; 阶段名称，写入剖析日志的 [phase=<name> ms=<n>] 标记。
;; thunk : procedure
;; 无参过程，被计时执行并返回其结果。
;;
;; 返回值
;; ----
;; any
;; 始终返回 thunk 的执行结果。剖析关闭（PI_STARTUP_PROFILE 未开启）时直接调用
;; thunk，无任何额外开销；开启时记录起止时间并经 (liii logging) 落盘到
;; ~/.gf/agent/logs/pi-startup-YYYY-MM-DD.log，文件 I/O 异常被静默捕获、绝不影响
;; 返回值。无论开关状态，thunk 都会被执行恰好一次。

(import (liii check) (liii os) (gfcode app cli startup-profile))

(check-set-mode! 'report-failed)

;; 1. 剖析关闭：直接返回 thunk 结果，thunk 执行一次
(unsetenv "PI_STARTUP_PROFILE")
(let ((count 0))
  (let ((result
          (pi-startup-phase "test-off" (lambda () (set! count (+ count 1)) 'ok))
        ) ;result
       ) ;
    (check result => 'ok)
    (check count => 1)
  ) ;let
) ;let

;; 2. 剖析关闭：thunk 抛出的异常正常传播（不被剖析逻辑吞掉）
(unsetenv "PI_STARTUP_PROFILE")
(check-catch 'test-error
  (pi-startup-phase "test-off-throw" (lambda () (error 'test-error "boom")))
) ;check-catch

;; 3. 剖析开启：仍返回 thunk 结果，thunk 执行一次（文件 I/O 静默 best-effort）
(putenv "PI_STARTUP_PROFILE" "on")
(let ((count 0))
  (let ((result (pi-startup-phase "test-on" (lambda () (set! count (+ count 1)) 42))))
    (check result => 42)
    (check count => 1)
  ) ;let
) ;let

;; 4. 剖析开启：thunk 抛出的异常正常传播
(putenv "PI_STARTUP_PROFILE" "on")
(check-catch 'test-error
  (pi-startup-phase "test-on-throw" (lambda () (error 'test-error "boom")))
) ;check-catch

;; 5. name 为任意字符串均不报错（仅作为日志标记）
(unsetenv "PI_STARTUP_PROFILE")
(check (pi-startup-phase "" (lambda () 'empty-name)) => 'empty-name)

(unsetenv "PI_STARTUP_PROFILE")

(check-report)
