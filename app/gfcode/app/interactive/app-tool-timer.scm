;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;; 运行中 bash 工具卡片 Elapsed 计时器推进：
;; bash 命令执行期间（编译、测试、长时间任务等），每隔 1000ms（1秒）触发一次整帧渲染，
;; 驱动卡片内部 Elapsed 时间自动推进并上屏，对齐 pi 运行中卡片的时间变化行为。
(define-library (gfcode app interactive app-tool-timer)
  (export %tool-timer-frame-interval-ms pi-app-has-pending-bash-tool?
    pi-app-tool-timer-tick! %pi-app-tool-pending-bash-count
    %pi-app-tool-pending-bash-inc! %pi-app-tool-pending-bash-dec!
    %pi-app-tool-pending-bash-sync! %pi-app-tool-track-pending-bash!
    %pi-app-tool-pending-bash-audit! %pi-app-tool-finish-pending-bash!
  ) ;export
  (import (scheme base)
    (liii date-time)
    (liii hash-table)
    (liii comparator)
    (liii tui)
    (gfcode app interactive state)
    (gfcode app interactive render)
    (gfcode app interactive views)
    (only (gfcode app interactive views tool-card)
      %tool-card-set-on-complete!
      %tool-card-abort!
    ) ;only
  ) ;import
  (begin

    (define %tool-timer-frame-interval-ms 1000)

    (define (%pi-app-tool-pending-bash-count app)
      (%pi-app-pending-bash-count app)
    ) ;define

    (define (%pi-app-tool-pending-bash-inc! app)
      (%pi-app-pending-bash-count-set! app (+ 1 (%pi-app-pending-bash-count app)))
    ) ;define

    (define (%pi-app-tool-pending-bash-dec! app)
      (%pi-app-pending-bash-count-set! app
        (max 0 (- (%pi-app-pending-bash-count app) 1))
      ) ;%pi-app-pending-bash-count-set!
    ) ;define

    (define (%pi-app-pending-bash-ht app)
      (or (%pi-app-pending-bash-cards app)
        (let ((ht (make-hash-table (make-eq-comparator))))
          (%pi-app-pending-bash-cards-set! app ht)
          ht
        ) ;let
      ) ;or
    ) ;define

    (define (%pi-app-tool-track-pending-bash! app card)
      (when (tool-card-pending-bash? card)
        (let ((ht (%pi-app-pending-bash-ht app)))
          (unless (eq? (hash-table-ref ht card) 'tracked)
            (hash-table-set! ht card 'tracked)
            (%pi-app-tool-pending-bash-inc! app)
            (%tool-card-set-on-complete! card
              (lambda (c)
                (when (eq? (hash-table-ref ht c) 'tracked)
                  (hash-table-delete! ht c)
                  (%pi-app-tool-pending-bash-dec! app)
                ) ;when
              ) ;lambda
            ) ;%tool-card-set-on-complete!
          ) ;unless
        ) ;let
      ) ;when
    ) ;define

    (define (%pi-app-tool-pending-bash-sync! app)
      (let ((ht (%pi-app-pending-bash-ht app)))
        (hash-table-for-each (lambda (card val) (%tool-card-set-on-complete! card #f))
          ht
        ) ;hash-table-for-each
        (hash-table-clear! ht)
        (%pi-app-pending-bash-count-set! app 0)
        (for-each (lambda (entry) (%pi-app-tool-track-pending-bash! app (cdr entry)))
          (%pi-app-tool-cards app)
        ) ;for-each
        (for-each
          (lambda (card)
            (when (and (tool-card-pending-bash? card) (not (hash-table-ref ht card)))
              (hash-table-set! ht card 'orphan)
            ) ;when
          ) ;lambda
          (container-children (%pi-app-chat app))
        ) ;for-each
        (%pi-app-pending-bash-audit-set! app (current-monotonic-millis))
      ) ;let
    ) ;define

    (define (%pi-app-tool-finish-pending-bash! app)
      (for-each
        (lambda (entry)
          (let ((card (cdr entry)))
            (when (tool-card-pending-bash? card)
              (%tool-card-abort! card)
            ) ;when
          ) ;let
        ) ;lambda
        (%pi-app-tool-cards app)
      ) ;for-each
      (%pi-app-tool-pending-bash-sync! app)
    ) ;define

    (define (%pi-app-tool-pending-bash-audit! app now)
      (%pi-app-pending-bash-audit-set! app now)
      (let ((ht (%pi-app-pending-bash-ht app)))
        (let ((alive (make-hash-table (make-eq-comparator))))
          (for-each
            (lambda (entry)
              (let ((card (cdr entry)))
                (when (tool-card-pending-bash? card)
                  (hash-table-set! alive card #t)
                ) ;when
              ) ;let
            ) ;lambda
            (%pi-app-tool-cards app)
          ) ;for-each
          (for-each (lambda (card)
                      (when (tool-card-pending-bash? card)
                        (hash-table-set! alive card #t)
                      ) ;when
                    ) ;lambda
            (container-children (%pi-app-chat app))
          ) ;for-each
          (let ((stale
                  (hash-table-fold
                    (lambda (card val acc)
                      (if (and (tool-card-pending-bash? card) (hash-table-ref alive card))
                        acc
                        (cons card acc)
                      ) ;if
                    ) ;lambda
                    '()
                    ht
                  ) ;hash-table-fold
                ) ;stale
               ) ;
            (for-each
              (lambda (card)
                (when (eq? (hash-table-ref ht card) 'tracked)
                  (%pi-app-tool-pending-bash-dec! app)
                ) ;when
                (hash-table-delete! ht card)
                (%tool-card-set-on-complete! card #f)
              ) ;lambda
              stale
            ) ;for-each
          ) ;let
          (for-each (lambda (entry) (%pi-app-tool-track-pending-bash! app (cdr entry)))
            (%pi-app-tool-cards app)
          ) ;for-each
          (for-each
            (lambda (card)
              (unless (eq? (hash-table-ref ht card) 'orphan)
                (%pi-app-tool-track-pending-bash! app card)
              ) ;unless
            ) ;lambda
            (container-children (%pi-app-chat app))
          ) ;for-each
        ) ;let
      ) ;let
    ) ;define

    (define (pi-app-has-pending-bash-tool? app)
      (or
        (let loop
          ((cards (%pi-app-tool-cards app)))
          (cond ((null? cards) #f)
                ((tool-card-pending-bash? (cdar cards)) #t)
                (else (loop (cdr cards)))
          ) ;cond
        ) ;let
        (let loop
          ((children (container-children (%pi-app-chat app))))
          (cond ((null? children) #f)
                ((tool-card-pending-bash? (car children)) #t)
                (else (loop (cdr children)))
          ) ;cond
        ) ;let
      ) ;or
    ) ;define

    (define (pi-app-tool-timer-tick! app)
      (let ((now (current-monotonic-millis)) (audit (%pi-app-pending-bash-audit app)))
        (when (or (not audit) (>= (- now audit) %tool-timer-frame-interval-ms))
          (%pi-app-tool-pending-bash-audit! app now)
        ) ;when
        (if (zero? (%pi-app-tool-pending-bash-count app))
          (begin
            (when (pi-app-tool-timer-last-tick app)
              (%pi-app-tool-timer-last-tick-set! app #f)
            ) ;when
            #f
          ) ;begin
          (let ((last (pi-app-tool-timer-last-tick app)))
            (cond ((not last) (%pi-app-tool-timer-last-tick-set! app now) #f)
                  ((>= (- now last) %tool-timer-frame-interval-ms)
                   (%pi-app-tool-timer-last-tick-set! app now)
                   (pi-app-render! app)
                   #t
                  ) ;
                  (else #f)
            ) ;cond
          ) ;let
        ) ;if
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
