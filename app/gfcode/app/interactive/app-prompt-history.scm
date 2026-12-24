;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; 跨会话 prompt 历史灌入：把会话目录里各会话的 user 提问灌进编辑器历史，
;; 让 Arrow Up / ctrl-p 能翻到当前目录所有会话的提问。
;;
;; 懒加载：只在首次按 Up / ctrl-p 时由 pi-app-handle-input! 触发一次，
;; 启动、恢复会话与重建聊天区都不新增磁盘读取；幂等：重复调用不再读盘。
(define-library (gfcode app interactive app-prompt-history)
  (export pi-app-seed-prompt-history!)
  (import (scheme base)
    (liii list)
    (liii string)
    (liii tui)
    (liii pi code core prompt-history)
    (gfcode app interactive state)
  ) ;import
  (begin

    (define %prompt-history-limit 100)

    (define (%dedup-newest-first texts)
      (let loop
        ((rest texts) (seen '()) (acc '()))
        (cond ((null? rest) (reverse acc))
              ((member (car rest) seen) (loop (cdr rest) seen acc))
              (else (loop (cdr rest) (cons (car rest) seen) (cons (car rest) acc)))
        ) ;cond
      ) ;let
    ) ;define

    (define (%disk-prompts dir)
      (catch #t
        (lambda () (pi-dir-prompt-history dir %prompt-history-limit))
        (lambda _ '())
      ) ;catch
    ) ;define

    (define (%seed-history! history dir)
      (let* ((memory (%dedup-newest-first (history-entries history)))
             (disk (%dedup-newest-first (%disk-prompts dir)))
             (fresh
               (filter (lambda (text) (not (member text memory))) disk)
             ) ;fresh
            ) ;
        (unless (null? fresh)
          (for-each (lambda (text) (history-push! history text)) (reverse fresh))
          (for-each (lambda (text) (history-push! history text)) (reverse memory))
        ) ;unless
      ) ;let*
    ) ;define

    (define (pi-app-seed-prompt-history! app)
      (if (pi-app-prompt-history-seeded? app)
        #f
        (let ((dir (pi-app-session-dir app)))
          (%pi-app-prompt-history-seeded?-set! app #t)
          (when (and (string? dir) (not (string-null? dir)))
            (%seed-history! (editor-history (pi-app-editor app)) dir)
          ) ;when
          #t
        ) ;let
      ) ;if
    ) ;define

  ) ;begin
) ;define-library
