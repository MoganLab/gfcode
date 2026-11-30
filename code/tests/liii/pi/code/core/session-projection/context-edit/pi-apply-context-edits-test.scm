;; pi-apply-context-edits
;; message 和 custom_message 支持替换及删除；custom 状态不参与编辑。
;;
;; 语法
;; ----
;; (pi-apply-context-edits context-entries)
;;
;; 参数
;; ----
;; context-entries : list
;; 上下文条目列表。
;;
;; 返回值
;; ----
;; 两个值
;; 应用编辑后的条目列表与被忽略的编辑 ID 列表。

(import (liii check) (liii pi code core session-projection context-edit))

(check-set-mode! 'report-failed)

;; 1. 无编辑条目时原样返回
(let-values (((entries ignored) (pi-apply-context-edits '())))
  (check entries => '())
  (check ignored => '())
) ;let-values

(define card
  '((type . "custom_message")
    (id . "note")
    (content . "old")
    (display . #f)
    (customType . "note")
    (details (n . 1)))
) ;define

(define (edit-card replacement)
  (pi-apply-context-edits
    (list card
      `((type . "context_edit")
        (targetId . "note")
        (replacement . ,replacement))
    ) ;list
  ) ;pi-apply-context-edits
) ;define

(for-each
  (lambda (content)
    (let-values (((entries ignored) (edit-card `((content . ,content)))))
      (check (car entries)
        =>
        `((type . "custom_message")
          (id . "note")
          (content . ,content)
          (display . #f)
          (customType . "note")
          (details (n . 1)))
      ) ;check
      (check ignored => '())
    ) ;let-values
  ) ;lambda
  (list "edited" #((("type" . "text") ("text" . "block"))))
) ;for-each

(let-values (((entries ignored) (edit-card 'null)))
  (check entries => '())
  (check ignored => '())
) ;let-values

(check-report)
