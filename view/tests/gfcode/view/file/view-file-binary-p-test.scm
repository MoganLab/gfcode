;; view-file-binary?
;; 扫描前若干字节判断文件是否为二进制：命中 NUL 字节即视为二进制。其余 C0 控制字符（含 ESC、DEL）不据此拒绝。
;;
;; 语法
;; ----
;; (view-file-binary? path)
;;
;; 参数
;; ----
;; path : string | path-value
;; 文件路径。
;;
;; 返回值
;; ----
;; boolean
;; 命中 NUL 字节为 #t，普通文本文件为 #f。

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
    (path-write-bytes (file "bin.dat") (bytevector 65 66 0 67))
    (check-true (view-file-binary? (file "bin.dat")))

    (path-write-text (file "hello.txt") "Hello\n")
    (check-false (view-file-binary? (file "hello.txt")))

    ;; 其他 C0 控制字符与 DEL 不视为二进制。
    (path-write-bytes (file "ctrl.bin") (bytevector 65 1 66))
    (check-false (view-file-binary? (file "ctrl.bin")))
    (path-write-bytes (file "del.bin") (bytevector 72 127 73))
    (check-false (view-file-binary? (file "del.bin")))
  ) ;lambda
) ;with-temp-dir

(check-report)
