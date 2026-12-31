;; parse-pi-args
;; 解析 Pi 命令行中的 --session 恢复参数（兼容 Pi 的 --session <path|id>）。
;;
;; 语法
;; ----
;; (parse-pi-args argv)
;;
;; 参数
;; ----
;; argv : list
;; 不包含可执行文件名称的字符串参数列表。
;;
;; 返回值
;; ----
;; alist
;; 解析后的参数字典。

(import (liii check) (liii pi code cli args))

(check-set-mode! 'report-failed)

;; --session 参数解析

;; 1. 默认未指定为 #f
(check (pi-args-ref (parse-pi-args '()) 'session-file) => #f)

;; 2. 空格传参：写入 session-file 字段
(check (pi-args-ref (parse-pi-args '("--session" "/tmp/explicit.jsonl")) 'session-file)
  =>
  "/tmp/explicit.jsonl"
) ;check

;; 3. 也支持部分 UUID 形式的值
(check (pi-args-ref (parse-pi-args '("--session" "01a2c9d4")) 'session-file)
  =>
  "01a2c9d4"
) ;check

;; 4. 不吞掉后续位置参数
(let ((parsed (parse-pi-args '("--session" "/tmp/s" "hello"))))
  (check (pi-args-ref parsed 'session-file) => "/tmp/s")
  (check (pi-args-ref parsed 'messages) => '("hello"))
) ;let

;; 5. 位于 -- 之后时作为普通消息，不触发选项解析
(let ((parsed (parse-pi-args '("--" "--session" "x"))))
  (check (pi-args-ref parsed 'session-file) => #f)
  (check (pi-args-ref parsed 'messages) => '("--session" "x"))
) ;let

;; 6. --session 与 --session-dir 可共存，各写入独立字段
(let ((parsed (parse-pi-args '("--session-dir" "/tmp/dir" "--session" "abc"))))
  (check (pi-args-ref parsed 'session-dir) => "/tmp/dir")
  (check (pi-args-ref parsed 'session-file) => "abc")
) ;let

(check-report)
