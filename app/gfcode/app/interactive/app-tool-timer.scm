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
    %pi-app-tool-pending-bash-sync!
  ) ;export
  (import (scheme base)
    (liii date-time)
    (liii tui)
    (gfcode app interactive state)
    (gfcode app interactive render)
    (gfcode app interactive views)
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

    (define (%pi-app-tool-pending-bash-sync! app)
      (let loop
        ((rest (%pi-app-tool-cards app)) (n 0))
        (if (null? rest)
          (%pi-app-pending-bash-count-set! app n)
          (loop (cdr rest) (+ n (if (tool-card-pending-bash? (cdar rest)) 1 0)))
        ) ;if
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
      (if (zero? (%pi-app-tool-pending-bash-count app))
        (begin
          (when (pi-app-tool-timer-last-tick app)
            (%pi-app-tool-timer-last-tick-set! app #f)
          ) ;when
          #f
        ) ;begin
        (let ((now (current-monotonic-millis)) (last (pi-app-tool-timer-last-tick app)))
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
    ) ;define

  ) ;begin
) ;define-library
