;; pi-file-mutation-key
;; 将 write/edit 的目标路径转换为批次内互斥队列比较键。
;;
;; 语法
;; ----
;; (pi-file-mutation-key raw-path cwd)
;;
;; 参数
;; ----
;; raw-path : string?，绝对或相对路径，可不存在。
;; cwd : string?，解析相对路径使用的工作目录。
;;
;; 返回值
;; ----
;; string?，绝对路径键，折叠 . / ..；Windows 统一 / 分隔符并转小写。
;; raw-path 或 cwd 非字符串时抛出 type-error。

(import (scheme base)
  (liii check)
  (liii string)
  (liii os)
  (liii path)
  (liii pi code core tools mutation-queue)
) ;import

(check-set-mode! 'report-failed)

(let* ((cwd (getcwd))
       (key (pi-file-mutation-key "new-dir/../missing.txt" cwd))
       (again (pi-file-mutation-key "missing.txt" cwd))
      ) ;
  (check-true (string? key))
  (check key => again)
  (check-false (string-contains? key ".."))
) ;let*

(when (os-windows?)
  (let ((a (pi-file-mutation-key "Some\\Missing.TXT" (getcwd)))
        (b (pi-file-mutation-key "some/missing.txt" (getcwd)))
       ) ;
    (check a => b)
    (check-false (string-contains? a "\\"))
  ) ;let
) ;when

(check-catch 'type-error (pi-file-mutation-key #f (getcwd)))
(check-catch 'type-error (pi-file-mutation-key "a.txt" #f))

(check-report)
