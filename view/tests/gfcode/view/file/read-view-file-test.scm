;; read-view-file, view-file-readable?, view-file-binary?
;; 通用文件读取与二进制检测，供 gf view 直接阅读和差异阅读器 v 全文阅读共用。
;;
;; 语法
;; ----
;; (read-view-file path)
;; (view-file-readable? path)
;; (view-file-binary? path)
;;
;; 参数
;; ----
;; path : string | path-value
;; 文件路径。
;;
;; 返回值
;; ----
;; read-view-file 返回两个值：清理后的文本与错误描述。
;;   成功时为 (values text #f)，text 已移除终端控制序列。
;;   路径不存在、为目录、为二进制文件或读取异常时为 (values #f err)。
;; view-file-readable? 返回布尔值：普通文件且非二进制为 #t。
;; view-file-binary? 返回布尔值：命中 NUL 字节为 #t。

(import (scheme base)
  (liii check)
  (liii path)
  (liii string)
  (liii tempfile)
  (only (liii os) delete-file)
  (gfcode view file)
) ;import
(check-set-mode! 'report-failed)

(with-temp-dir
  (lambda (dir)
    (define (file name)
      (path->string (path-join dir name))
    ) ;define
    ;; 普通文本文件可读，并清理终端控制序列。
    (path-write-text (file "hello.txt") "Hello\x1b;[2JWorld\n")
    (let-values (((text err) (read-view-file (file "hello.txt"))))
      (check err => #f)
      (check text => "HelloWorld\n")
    ) ;let-values

    ;; 中文与空行保留。
    (path-write-text (file "zh.txt") "你好\n\n世界\n")
    (let-values (((text err) (read-view-file (file "zh.txt"))))
      (check err => #f)
      (check text => "你好\n\n世界\n")
    ) ;let-values

    ;; 空文件可读。
    (path-write-text (file "empty.txt") "")
    (let-values (((text err) (read-view-file (file "empty.txt"))))
      (check err => #f)
      (check text => "")
    ) ;let-values

    ;; 包含 NUL 字节的二进制文件不可读。
    (path-write-bytes (file "bin.dat") (bytevector 65 66 0 67))
    (let-values (((text err) (read-view-file (file "bin.dat"))))
      (check text => #f)
      (check-true (string-contains? err "binary file not supported"))
    ) ;let-values

    ;; 包含其他 C0 控制字符的字节不视为二进制，仍清理为安全文本。
    (path-write-bytes (file "ctrl.bin") (bytevector 65 1 66))
    (let-values (((text err) (read-view-file (file "ctrl.bin"))))
      (check err => #f)
      (check text => "AB")
    ) ;let-values

    ;; DEL（0x7f）单独出现不视为二进制，由 sanitize-display-text 清理。
    (path-write-bytes (file "del.bin") (bytevector 72 127 73))
    (let-values (((text err) (read-view-file (file "del.bin"))))
      (check err => #f)
      (check text => "HI")
    ) ;let-values

    ;; 含制表符、回车、换行的纯文本不视为二进制。
    (path-write-text (file "tabs.txt") "a\tb\nc\rd\n")
    (let-values (((text err) (read-view-file (file "tabs.txt"))))
      (check err => #f)
      (check-true (string-contains? text "a"))
    ) ;let-values

    ;; 可读性判定。
    (check-true (view-file-readable? (file "hello.txt")))
    (check-false (view-file-readable? (file "bin.dat")))
    (check-true (view-file-binary? (file "bin.dat")))
    (check-false (view-file-binary? (file "hello.txt")))
    (check-false (view-file-binary? (file "ctrl.bin")))

    ;; 不存在的文件：读取返回错误。
    (let-values (((text err) (read-view-file (file "no-such.xyz"))))
      (check text => #f)
      (check-true (string-contains? err "cannot read file"))
    ) ;let-values

    ;; 目录不可读：path-file? 为 #f，返回错误。
    (let-values (((text err) (read-view-file dir)))
      (check text => #f)
      (check-true (string-contains? err "cannot read file"))
    ) ;let-values
  ) ;lambda
) ;with-temp-dir

(check-report)
