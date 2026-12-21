;; view-file-readable?
;; 判断路径是否为可读的普通文本文件：普通文件且非二进制为 #t。
;;
;; 语法
;; ----
;; (view-file-readable? path)
;;
;; 参数
;; ----
;; path : string | path-value
;; 文件路径。
;;
;; 返回值
;; ----
;; boolean
;; 普通文件且非二进制为 #t；目录、不存在或二进制文件为 #f。

(import (scheme base)
  (liii check)
  (liii path)
  (liii tempfile)
  (gfcode view file)
) ;import
(check-set-mode! 'report-failed)

(with-temp-dir
  (lambda (dir)
    (define (file name)
      (path->string (path-join dir name))
    ) ;define
    (path-write-text (file "hello.txt") "Hello\n")
    (check-true (view-file-readable? (file "hello.txt")))

    (path-write-bytes (file "bin.dat") (bytevector 65 0 66))
    (check-false (view-file-readable? (file "bin.dat")))

    (check-false (view-file-readable? (file "no-such.xyz")))
    (check-false (view-file-readable? dir))
  ) ;lambda
) ;with-temp-dir

(check-report)
