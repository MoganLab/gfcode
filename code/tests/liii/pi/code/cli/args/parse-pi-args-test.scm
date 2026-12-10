;; parse-pi-args
;; 解析 gf pi 命令行参数为 <pi-cli-args> 记录（含默认字段）。
;;
;; 语法
;; ----
;; (parse-pi-args args) -> <pi-cli-args>
;;
;; 参数
;; ----
;; args : list
;; 命令行参数字符串列表。
;;
;; 返回值
;; ------
;; <pi-cli-args>
;; 解析结果记录；未出现的字段取默认值。

(import (scheme base) (liii check) (liii pi code cli args))

(check-set-mode! 'report-failed)

;; 空参数：默认值与 record 谓词
(let ((res (parse-pi-args '())))
  (check-true (pi-cli-args? res))
  (check (pi-args-ref res 'provider) => #f)
  (check (pi-args-ref res 'print) => #f)
  (check (pi-args-ref res 'gfsh) => #t)
  (check (pi-args-ref res 'skill-paths) => '())
) ;let

;; 支持 --bash 选项：强制用 bash，关闭默认的 gfsh
(let ((res (parse-pi-args '("--bash"))))
  (check (pi-args-ref res 'gfsh) => #f)
) ;let

;; --no-prompt-history：关闭跨会话 Arrow Up 历史，默认不关闭
(let ((res (parse-pi-args '("--no-prompt-history"))))
  (check (pi-args-ref res 'no-prompt-history) => #t)
  (check (pi-args-ref res 'no-session) => #f)
) ;let

(let ((res (parse-pi-args '())))
  (check (pi-args-ref res 'no-prompt-history) => #f)
) ;let

;; 与 --no-session 互不影响，且不会落入 unknown-flags
(let ((res (parse-pi-args '("--no-session" "--no-prompt-history"))))
  (check (pi-args-ref res 'no-session) => #t)
  (check (pi-args-ref res 'no-prompt-history) => #t)
  (check (pi-args-ref res 'unknown-flags '()) => '())
) ;let

;; 基本标志与带值参数
(let ((res (parse-pi-args '("-p" "--model" "gemini-3.8-flash" "--no-skills"))))
  (check (pi-args-ref res 'print) => #t)
  (check (pi-args-ref res 'model) => "gemini-3.8-flash")
  (check (pi-args-ref res 'no-skills) => #t)
) ;let

;; 可重复参数累加
(let ((res (parse-pi-args '("--append-system-prompt" "one"
                            "--append-system-prompt" "two"))
      ) ;res
     ) ;
  (check (pi-args-ref res 'append-system-prompt) => '("one" "two"))
) ;let

;; 位置消息与未知标志
(let ((res (parse-pi-args '("hello" "--unknown-flag"))))
  (check (pi-args-ref res 'messages) => '("hello"))
  (check-true (pair? (member "--unknown-flag" (pi-args-ref res 'unknown-flags '())))
  ) ;check-true
) ;let

;; --read-only：解析为 read-only #t，不落入 unknown-flags
(let ((res (parse-pi-args '("--read-only"))))
  (check (pi-args-ref res 'read-only) => #t)
  (check (pi-args-ref res 'unknown-flags '()) => '())
) ;let

(check-report)
