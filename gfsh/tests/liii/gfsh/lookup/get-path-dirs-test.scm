;; get-path-dirs
;; 读取 PATH 环境变量并拆分为目录列表。
;;
;; 语法
;; ----
;; (get-path-dirs)
;;
;; 参数
;; ----
;; 无参数。
;;
;; 返回值
;; ----
;; (list-of string?)
;; PATH 未设置或为空时返回空列表；否则返回按路径分隔符拆分的目录列表，
;; 空段替换为 "."（当前目录）。

(import (scheme base) (liii check) (liii os) (liii string) (liii gfsh lookup))

(check-set-mode! 'report-failed)

(let ((dirs (get-path-dirs)))
  (check-true (list? dirs))
  (cond
    ;; PATH 未设置/为空：空列表
    ((or (not (getenv "PATH")) (string-null? (getenv "PATH")))
     (check (get-path-dirs) => '())
    ) ;
    (else
      ;; 非空：每项为非空字符串（空段已替换为 "."）
      (for-each
        (lambda (d) (check-true (string? d)) (check-true (> (string-length d) 0)))
        dirs
      ) ;for-each
    ) ;else
  ) ;cond
) ;let

(check-report)
