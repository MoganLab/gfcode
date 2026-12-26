;; append-session-entry-at-leaf! 在空会话文件上追加必须报错
;; verified 路径此前跳过非空文件检查，在空文件上以 leaf #f 与 verified-leaf? #t
;; 追加会成功，使首条记录不是会话头，read-session-id 随后无法读取该会话。
;; 修复后无论 verified-leaf? 取值如何都拒绝空文件（缺会话头）。
;;
;; 语法
;; ----
;; (append-session-entry-at-leaf! empty-file #f make-entry verified-leaf?)
;; 断言两种 verified-leaf? 取值都抛 value-error，且文件保持为空。
;;
;; 参数
;; ----
;; empty-file : 不存在的空会话文件路径。make-entry : 条目构造过程。
;;
;; 返回值
;; ----
;; 抛 value-error，文件不被创建或保持为空，read-session-id 无法读出 id。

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

;; 空文件（不存在）：verified-leaf? #t 与 #f 都必须报 value-error且不创建文件。
(let ((file
        (path->string (path-join (path-temp-dir) (string-append "ext-empty-" (uuid4))))
      ) ;file
     ) ;
  (dynamic-wind (lambda () #t)
    (lambda ()
      (check (file-exists? file) => #f)
      ;; verified-leaf? #t：跳过父校验的快速路径仍必须拒绝空文件。
      (check-catch 'value-error (append-session-entry-at-leaf! file #f state #t))
      ;; verified-leaf? #f：全量校验路径同样拒绝空文件。
      (check-catch 'value-error (append-session-entry-at-leaf! file #f state #f))
      ;; 文件未被创建（追加前即被拒绝）。
      (check (file-exists? file) => #f)
    ) ;lambda
    (lambda () (when (file-exists? file) (delete-file file)))
  ) ;dynamic-wind
) ;let

;; 存在但为空的文件同样被拒绝。
(let ((file
        (path->string (path-join (path-temp-dir) (string-append "ext-zero-" (uuid4))))
      ) ;file
     ) ;
  (dynamic-wind
    (lambda () (let ((port (open-output-file file "w"))) (close-output-port port)))
    (lambda ()
      (check (file-exists? file) => #t)
      (check-catch 'value-error (append-session-entry-at-leaf! file #f state #t))
      (check-catch 'value-error (append-session-entry-at-leaf! file #f state #f))
      ;; 文件仍为空。
      (check (file-exists? file) => #t)
      (check (path-read-lines file) => '())
    ) ;lambda
    (lambda () (when (file-exists? file) (delete-file file)))
  ) ;dynamic-wind
) ;let

(check-report)
