;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; 队列注入与撤回：steering / follow-up 消息的通道写入、显示列表同步，
;; 以及 ESC 撤回时的队列还原，从 app-events.scm 拆出以控制单文件行数
(define-library (gfcode app interactive app-queue)
  (export pi-app-queue-steering! pi-app-queue-follow-up!
    pi-app-remove-pending-message! pi-app-restore-queues!
    %pi-app-send-abort-signals! %pi-app-restore-to-editor! pi-app-handle-escape!
  ) ;export
  (import (scheme base)
    (liii go)
    (liii list)
    (liii string)
    (liii tui)
    (liii pi agent queue)
    (gfcode app interactive state)
    (gfcode app interactive render)
    (gfcode app interactive app-bash)
  ) ;import
  (begin

    (define (%chan-offer! ch msg)
      (catch #t (lambda () (chan-send! ch msg 1000)) (lambda args #f))
    ) ;define

    (define (%remove-first texts text)
      (let loop
        ((rest texts) (acc '()))
        (cond ((null? rest) (reverse acc))
              ((equal? (car rest) text) (append (reverse acc) (cdr rest)))
              (else (loop (cdr rest) (cons (car rest) acc)))
        ) ;cond
      ) ;let
    ) ;define

    (define (pi-app-queue-steering! app text)
      (%chan-offer! (pi-app-steering-chan app) text)
      (%pi-app-steering-pending-set! app
        (append (%pi-app-steering-pending app) (list text))
      ) ;%pi-app-steering-pending-set!
    ) ;define

    (define (pi-app-queue-follow-up! app text)
      (%chan-offer! (pi-app-follow-up-chan app) text)
      (%pi-app-follow-up-pending-set! app
        (append (%pi-app-follow-up-pending app) (list text))
      ) ;%pi-app-follow-up-pending-set!
    ) ;define

    (define (pi-app-remove-pending-message! app text)
      (let ((steering (%pi-app-steering-pending app)))
        (if (member text steering)
          (%pi-app-steering-pending-set! app (%remove-first steering text))
          (%pi-app-follow-up-pending-set! app
            (%remove-first (%pi-app-follow-up-pending app) text)
          ) ;%pi-app-follow-up-pending-set!
        ) ;if
      ) ;let
    ) ;define

    (define (%drain-chan ch)
      (let loop
        ((acc '()))
        (let ((m (catch #t (lambda () (chan-try-recv! ch #f)) (lambda args #f))))
          (if (and (string? m) (not (string-null? m))) (loop (cons m acc)) (reverse acc))
        ) ;let
      ) ;let
    ) ;define

    (define (%chan-leftovers drained shown)
      (cond ((null? drained) '())
            ((member (car drained) shown) (%chan-leftovers (cdr drained) shown))
            (else (cons (car drained) (%chan-leftovers (cdr drained) shown)))
      ) ;cond
    ) ;define

    (define (pi-app-restore-queues! app)
      (let* ((steering (%pi-app-steering-pending app))
             (follow-up (%pi-app-follow-up-pending app))
             (items (pi-queue-restore-all! (pi-app-queue app)))
             (chan-steer (%drain-chan (pi-app-steering-chan app)))
             (chan-fu (%drain-chan (pi-app-follow-up-chan app)))
             (leftovers (%chan-leftovers (append chan-steer chan-fu) (append steering follow-up))
             ) ;leftovers
             (all (append steering follow-up items leftovers))
            ) ;
        (%pi-app-steering-pending-set! app '())
        (%pi-app-follow-up-pending-set! app '())
        all
      ) ;let*
    ) ;define

    (define (%pi-app-send-abort-signals! app q)
      (when (pi-queue-busy? q)
        (catch #t
          (lambda () (chan-send! (pi-app-abort-chan app) 'abort 0))
          (lambda args #f)
        ) ;catch
      ) ;when
      (when (pi-app-bash-running? app)
        (catch #t
          (lambda () (chan-send! (pi-app-bash-abort-chan app) 'abort 0))
          (lambda args #f)
        ) ;catch
      ) ;when
    ) ;define

    (define (%pi-app-restore-to-editor! app)
      (let* ((ed (pi-app-editor app))
             (restored (pi-app-restore-queues! app))
             (combined
               (string-join
                 (filter
                   (lambda (s) (and (string? s) (not (string-null? s))))
                   (list (string-join restored "\n\n") (editor-text ed))
                 ) ;filter
                 "\n\n"
               ) ;string-join
             ) ;combined
            ) ;
        (unless (string-null? combined)
          (editor-set-text! ed combined)
        ) ;unless
      ) ;let*
    ) ;define

    (define (pi-app-handle-escape! app)
      (let ((q (pi-app-queue app)))
        (if (and (pi-app-selection-active? app)
              (not (pi-queue-busy? q))
              (not (pi-app-bash-running? app))
            ) ;and
          (begin
            (pi-app-selection-clear! app)
            (pi-app-render! app)
            #t
          ) ;begin
          (begin
            (pi-app-selection-clear! app)
            (%pi-app-send-abort-signals! app q)
            (when (pi-queue-busy? q)
              (pi-queue-set-cancelling! q)
            ) ;when
            (%pi-app-restore-to-editor! app)
            (pi-app-render! app)
            #t
          ) ;begin
        ) ;if
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
