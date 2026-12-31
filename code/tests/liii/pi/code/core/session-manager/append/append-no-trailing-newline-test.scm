;; append-session-entry-at-leaf! 追加到缺少结尾换行的 JSONL 文件时不破坏记录边界
;; 已有文件不以换行结尾时，直接追加新条目会把它与上一行拼成不可读的单行，
;; 产生 parentId 悬空的孤儿条目。修复后追加前先补一个换行，使新条目独占一行，
;; 原有记录保持可读。
;;
;; 语法
;; ----
;; (save-session-header!) 后手写一条不以换行结尾的消息行，再调用
;; append-session-entry-at-leaf! 追加第二条，断言每行均可解析且父子链正确。
;;
;; 参数
;; ----
;; file : 会话文件路径。
;;
;; 返回值
;; ----
;; 追加成功，文件每行均可 string->json 解析，新条目的 parentId 指向首条消息。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii json)
  (liii path)
  (liii uuid)
  (liii pi ai message)
  (liii pi code core session-entry)
  (liii pi code core session-manager)
  (liii pi code core session-projection)
  (liii pi code core compaction session)
) ;import
(check-set-mode! 'report-failed)

(define (state id parent ts)
  (pi-session-custom-entry id parent ts "plan" "private")
) ;define

(let* ((file
         (path->string (path-join (path-temp-dir) (string-append "ext-no-trailing-nl-" (uuid4)))
         ) ;path->string
       ) ;file
       (first-id (uuid4))
      ) ;
  (dynamic-wind (lambda () (save-session-header! file "header" "ts" "/project"))
    (lambda ()
      ;; 手写一条消息行，故意不以换行结尾，模拟被破坏的 JSONL 尾部。
      (let* ((first-entry (pi-session-custom-message-entry first-id 'null "ts" "plan" "first" #f)
             ) ;first-entry
             (first-line (json->string (pi-session-entry->json first-entry)))
             (port (open-output-file file "a"))
            ) ;
        (display first-line port)
        (close-output-port port)
      ) ;let*
      ;; 在缺少结尾换行的文件上追加第二条条目。
      (let* ((second-id (append-session-entry-at-leaf! file first-id state))
             (lines (path-read-lines file))
            ) ;
        (check (string? second-id) => #t)
        ;; 每行均可解析为 JSON 对象，无拼接造成的不可读行。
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
        ;; 文件共 3 行：会话头、首条消息、新追加条目。
        (check (length lines) => 3)
      ) ;let*
      ;; 新条目的 parentId 指向首条消息，而非悬空。
      (let ((entries (pi-read-session-entries file)))
        (check (json-ref (car (reverse entries)) "parentId") => first-id)
      ) ;let
    ) ;lambda
    (lambda () (path-unlink file))
  ) ;dynamic-wind
) ;let*

(check-report)
