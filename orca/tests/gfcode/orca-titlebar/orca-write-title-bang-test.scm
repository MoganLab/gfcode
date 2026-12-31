;; orca-write-title!
;; 通过 ANSI OSC 序列把标题写到 stdout（\x1b]2;<title>\x07）。写入失败只记录
;; 日志，绝不抛出。
;;
;; 语法
;; ----
;; (orca-write-title! title)
;;
;; 参数
;; ----
;; title : string
;; 标题文本。
;;
;; 返回值
;; ----
;; unspecified
;; 写入成功无返回，失败时记录日志。

(import (scheme base) (liii check) (liii string) (gfcode orca-titlebar))

(check-set-mode! 'report-failed)

;; 1. 正常写入不抛出
(orca-write-title! "hello")
(check-true #t)

;; 2. 带特殊字符的标题不抛出
(orca-write-title! "π ⠋ session - cwd")
(check-true #t)

;; 3. 空标题不抛出
(orca-write-title! "")
(check-true #t)

(check-report)
