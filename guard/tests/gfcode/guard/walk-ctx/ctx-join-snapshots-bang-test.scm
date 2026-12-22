;; ctx-join-snapshots-bang
;; 保守合并多个分支终态快照：cwd/变量在各分支不一致时标记未知（fail-closed）。
;;
;; 语法
;; ----
;; (ctx-join-snapshots! ctx snaps)
;;
;; 参数
;; ----
;; ctx : vector?
;; make-ctx 产生的分析上下文。
;;
;; snaps : list?
;; 各分支终态快照列表（ctx-snapshot 产生）。
;;
;; 返回值
;; ----
;; unspecified
;; 直接修改 ctx：cwd 一致则保留，不一致或任一不可定则未知；变量取值一致则
;; 保留，不一致或仅部分分支设置则存为 #f（未知）。空列表不修改 ctx。

(import (scheme base) (liii check) (gfcode guard walk-ctx))
(check-set-mode! 'report-failed)

(define (ctx-vars- ctx)
  (vector-ref ctx 2)
) ;define

(define (var-value ctx name)
  (cdr (assoc name (ctx-vars- ctx)))
) ;define

;; 空快照列表：不修改 ctx。
(let ((ctx (make-ctx "/ws")))
  (ctx-join-snapshots! ctx '())
  (check (ctx-cwd ctx) => "/ws")
  (check (ctx-cwd-known? ctx) => #t)
) ;let

;; 单分支：保留该分支的 cwd 与变量。
(let ((ctx (make-ctx "/ws")))
  (ctx-set-cwd! ctx "/ws/sub")
  (ctx-put-var! ctx "D" "a")
  (let ((snap (ctx-snapshot ctx)))
    (ctx-restore! ctx (ctx-snapshot (make-ctx "/orig")))
    (ctx-join-snapshots! ctx (list snap))
    (check (ctx-cwd ctx) => "/ws/sub")
    (check (ctx-cwd-known? ctx) => #t)
    (check (var-value ctx "D") => "a")
  ) ;let
) ;let

;; cwd 不一致 -> 未知。
(let ((ctx (make-ctx "/ws")))
  (let ((s1 (ctx-snapshot (begin (ctx-set-cwd! ctx "/a") ctx)))
        (s2 (ctx-snapshot (begin (ctx-set-cwd! ctx "/b") ctx)))
       ) ;
    (ctx-restore! ctx (ctx-snapshot (make-ctx "/ws")))
    (ctx-join-snapshots! ctx (list s1 s2))
    (check (ctx-cwd-known? ctx) => #f)
  ) ;let
) ;let

;; cwd 一致 -> 保留确定值。
(let ((ctx (make-ctx "/ws")))
  (let ((s1 (ctx-snapshot (begin (ctx-set-cwd! ctx "/a") ctx)))
        (s2 (ctx-snapshot (begin (ctx-set-cwd! ctx "/a") ctx)))
       ) ;
    (ctx-restore! ctx (ctx-snapshot (make-ctx "/ws")))
    (ctx-join-snapshots! ctx (list s1 s2))
    (check (ctx-cwd ctx) => "/a")
    (check (ctx-cwd-known? ctx) => #t)
  ) ;let
) ;let

;; 变量取值不一致 -> #f（未知）。
(let ((ctx (make-ctx "/ws")))
  (let ((s1 (ctx-snapshot (begin (ctx-put-var! ctx "D" "a") ctx)))
        (s2 (ctx-snapshot (begin (ctx-put-var! ctx "D" "b") ctx)))
       ) ;
    (ctx-restore! ctx (ctx-snapshot (make-ctx "/ws")))
    (ctx-join-snapshots! ctx (list s1 s2))
    (check (var-value ctx "D") => #f)
  ) ;let
) ;let

;; 变量取值一致 -> 保留确定值。
(let ((ctx (make-ctx "/ws")))
  (let ((s1 (ctx-snapshot (begin (ctx-put-var! ctx "D" "a") ctx)))
        (s2 (ctx-snapshot (begin (ctx-put-var! ctx "D" "a") ctx)))
       ) ;
    (ctx-restore! ctx (ctx-snapshot (make-ctx "/ws")))
    (ctx-join-snapshots! ctx (list s1 s2))
    (check (var-value ctx "D") => "a")
  ) ;let
) ;let

;; 仅部分分支设置变量 -> #f（未知）。
(let ((ctx (make-ctx "/ws")) (other (make-ctx "/ws")))
  (let ((s1 (ctx-snapshot (begin (ctx-put-var! ctx "D" "a") ctx)))
        (s2 (ctx-snapshot other))
       ) ;
    (ctx-join-snapshots! ctx (list s1 s2))
    (check (var-value ctx "D") => #f)
  ) ;let
) ;let

;; 任一分支 cwd 不可定 -> 未知。
(let ((ctx (make-ctx "/ws")))
  (let ((s1 (ctx-snapshot (begin (ctx-set-cwd! ctx "/a") ctx)))
        (s2 (ctx-snapshot (begin (ctx-set-cwd-unknown! ctx) ctx)))
       ) ;
    (ctx-restore! ctx (ctx-snapshot (make-ctx "/ws")))
    (ctx-join-snapshots! ctx (list s1 s2))
    (check (ctx-cwd-known? ctx) => #f)
  ) ;let
) ;let

(check-report)
