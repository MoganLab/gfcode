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

    ;; 磁盘侧早停上限与编辑器历史容量同口径（make-editor 默认 :history-size）
    (define %prompt-history-limit 100)

    ;; 新到旧去重：同一文本只保留最新一份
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

    ;; 灌入：先把磁盘提问按旧到新 push，再把内存条目按旧到新重推回栈顶。
    ;; history-push! 是头插、只与栈顶去重、每次调用都 history-reset!，
    ;; 所以顺序必须是先旧后新；灌入发生在首次按 Up 之前，此时历史浏览索引
    ;; 必为未进入状态，history-reset! 无副作用。
    ;; 内存条目恒在磁盘条目之前；磁盘里已被内存覆盖的文本不再重复入栈。
    ;; (liii tui) 不导出 entries 的写访问器，编辑器原有的内存条目无法删除，
    ;; 重推后它们留在历史最旧端（超出容量时优先被裁剪）。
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

    ;; 把磁盘提问灌进编辑器历史。
    ;; 返回 #t 表示本次完成了灌入流程（:session-dir 为 #f 时不读盘、历史不变），
    ;; 重复调用直接返回 #f。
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
