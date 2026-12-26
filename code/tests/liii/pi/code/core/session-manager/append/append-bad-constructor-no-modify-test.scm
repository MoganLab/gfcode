;; append-session-entry-at-leaf! 构造异常时不修改会话文件
;; 此前 newline 修复发生在 make-entry、链接校验与序列化之前：构造函数
;; 抛异常或返回错误链接时文件已被补入换行，append 虽失败文件却已改动，
;; 且该独立写入绕过 append-session-entry! 的退避重试、不保证端口关闭。
;; 修复后先构造、校验、序列化条目，再把必要的前导换行与条目在同一受
;; 保护的 append 中写入，构造异常时文件不被改动。
;;
;; 语法
;; ----
;; 在缺少结尾换行的会话上以会抛异常的 make-entry 调用
;; append-session-entry-at-leaf!，断言文件内容与调用前完全一致。
;;
;; 参数
;; ----
;; file : 缺少结尾换行的会话文件。bad-make-entry : 抛异常的构造过程。
;;
;; 返回值
;; ----
;; 调用抛异常；文件未被补换行，字节内容与调用前完全一致。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii json)
  (liii path)
  (liii uuid)
  (liii pi ai message)
  (liii pi code core session-entry)
  (liii pi code core session-manager)
) ;import
(check-set-mode! 'report-failed)

;; 以 path 对象或字符串构造一个缺少结尾换行的会话文件，返回其内容字节。

(define (make-unterminated file)
  (save-session-header! file "header" "ts" "/project")
  (let* ((first-id (uuid4))
         (first-entry (pi-session-custom-message-entry first-id 'null "ts" "plan" "first" #f)
         ) ;first-entry
         (first-line (json->string (pi-session-entry->json first-entry)))
         (port (open-output-file (path->string file) "a"))
        ) ;
    (display first-line port)
    (close-output-port port)
  ) ;let*
  (path-read-bytes (path->string file))
) ;define

;; 断言调用抛异常且文件内容不变。

(define (bad-make-entry-throws)
  (lambda (id parent ts) (error 'test-error "constructor intentionally fails"))
) ;define

;; 构造函数抛异常：verified 与非 verified 两种路径都不得改动文件。

(define (check-unmodified-on-throw file verified?)
  (let* ((before (make-unterminated file))
         (result
           (catch #t
             (lambda ()
               (append-session-entry-at-leaf! file (uuid4) (bad-make-entry-throws) verified?)
             ) ;lambda
             (lambda args 'caught)
           ) ;catch
         ) ;result
        ) ;
    (check result => 'caught)
    (check (path-read-bytes (path->string file)) => before)
  ) ;let*
) ;define

;; 链接校验失败（make-entry 返回错误的 parentId）也不改动文件。

(define (bad-linkage-make-entry expected-leaf)
  (lambda (id parent ts)
    ;; 故意用错误的 id 构造，使 parentId 与传入 leaf 不符。
    (pi-session-custom-message-entry id "wrong-parent" ts "plan" "x" #f)
  ) ;lambda
) ;define

(define (check-unmodified-on-bad-linkage file verified?)
  (let* ((before (make-unterminated file))
         (result
           (catch #t
             (lambda ()
               (append-session-entry-at-leaf! file
                 (uuid4)
                 (bad-linkage-make-entry (uuid4))
                 verified?
               ) ;append-session-entry-at-leaf!
             ) ;lambda
             (lambda args 'caught)
           ) ;catch
         ) ;result
        ) ;
    (check result => 'caught)
    (check (path-read-bytes (path->string file)) => before)
  ) ;let*
) ;define

(let ((file
        (path->string (path-join (path-temp-dir) (string-append "ext-bad-ctor-" (uuid4)))
        ) ;path->string
      ) ;file
     ) ;
  (dynamic-wind (lambda () #t)
    (lambda ()
      (check-unmodified-on-throw file #t)
      (check-unmodified-on-throw file #f)
      (check-unmodified-on-bad-linkage file #t)
      (check-unmodified-on-bad-linkage file #f)
    ) ;lambda
    (lambda () (when (file-exists? file) (delete-file file)))
  ) ;dynamic-wind
) ;let

(check-report)
