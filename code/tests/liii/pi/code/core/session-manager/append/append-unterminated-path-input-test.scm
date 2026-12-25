;; append-session-entry-at-leaf! 追加未终止会话时接受字符串与 path 对象输入
;; newline 修复分支此前把 file 直接传给 open-output-file，后者要求字符串；
;; 当会话文件以 path 对象传入且缺少结尾换行时触发该分支会抛 type-error。
;; 修复后 file 先归一化为字符串，修复分支对 string 与 path-value 均可用。
;;
;; 语法
;; ----
;; 分别以字符串与 path 对象作为 file，在缺少结尾换行的会话上追加条目，
;; 断言追加成功且每行均可解析。
;;
;; 参数
;; ----
;; file : string 或 path-value，指向缺少结尾换行的会话文件。
;;
;; 返回值
;; ----
;; 追加成功返回新 id；文件每行均可 string->json 解析，父子链正确。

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

(define (state id parent ts)
  (pi-session-custom-entry id parent ts "plan" "private")
) ;define

;; 在缺少结尾换行的 file 上追加第二条条目并断言边界正确。

(define (append-then-check file first-id)
  (let* ((second-id (append-session-entry-at-leaf! file first-id state))
         (lines (path-read-lines file))
        ) ;
    (check (string? second-id) => #t)
    (check
      (every
        (lambda (line)
          (let ((obj (catch #t (lambda () (string->json line)) (lambda _ #f))))
            (and (json-object? obj) (assoc "id" obj))
          ) ;let
        ) ;lambda
        lines
      ) ;every
      =>
      #t
    ) ;check
    (check (length lines) => 3)
  ) ;let*
) ;define

;; 用例 1：file 为字符串，会话文件缺少结尾换行。
(let* ((file
         (path->string (path-join (path-temp-dir) (string-append "ext-path-str-" (uuid4)))
         ) ;path->string
       ) ;file
       (first-id (uuid4))
      ) ;
  (dynamic-wind (lambda () (save-session-header! file "header" "ts" "/project"))
    (lambda ()
      (let* ((first-entry (pi-session-custom-message-entry first-id 'null "ts" "plan" "first" #f)
             ) ;first-entry
             (first-line (json->string (pi-session-entry->json first-entry)))
             (port (open-output-file (path->string file) "a"))
            ) ;
        (display first-line port)
        (close-output-port port)
      ) ;let*
      (append-then-check file first-id)
    ) ;lambda
    (lambda () (path-unlink file))
  ) ;dynamic-wind
) ;let*

;; 用例 2：file 为 path 对象，会话文件缺少结尾换行。
(let* ((file (path-join (path-temp-dir) (string-append "ext-path-obj-" (uuid4))))
       (first-id (uuid4))
      ) ;
  (dynamic-wind (lambda () (save-session-header! file "header" "ts" "/project"))
    (lambda ()
      (let* ((first-entry (pi-session-custom-message-entry first-id 'null "ts" "plan" "first" #f)
             ) ;first-entry
             (first-line (json->string (pi-session-entry->json first-entry)))
             (port (open-output-file (path->string file) "a"))
            ) ;
        (display first-line port)
        (close-output-port port)
      ) ;let*
      (append-then-check file first-id)
    ) ;lambda
    (lambda () (path-unlink file))
  ) ;dynamic-wind
) ;let*

(check-report)
