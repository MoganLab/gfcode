;; snapshot-equal?
;; 比较两个快照是否等价：cwd 的已知性与取值一致，且变量绑定集合一致（顺序无关，
;; 同名变量取值相同）。用于循环体定点收敛判定。
;;
;; 语法
;; ----
;; (snapshot-equal? a b)
;;
;; 参数
;; ----
;; a : vector?
;; b : vector?
;; 均为 ctx-snapshot 产生的三元素快照。
;;
;; 返回值
;; ----
;; boolean?
;; cwd 已知性一致、已知时取值相同、且变量绑定集合一致时为 #t，否则 #f。

(import (scheme base) (liii check) (gfcode guard walk-ctx))
(check-set-mode! 'report-failed)

(define (snap ctx)
  (ctx-snapshot ctx)
) ;define

;; 相同状态等价。
(let ((c (make-ctx "/ws")))
  (ctx-put-var! c "D" "a")
  (check (snapshot-equal? (snap c) (snap c)) => #t)
) ;let

;; 不同 cwd 已知性不等价。
(let ((c1 (make-ctx "/ws")) (c2 (make-ctx "/ws")))
  (ctx-set-cwd-unknown! c2)
  (check (snapshot-equal? (snap c1) (snap c2)) => #f)
) ;let

;; 不同 cwd 取值不等价。
(let ((c1 (make-ctx "/ws")) (c2 (make-ctx "/other")))
  (check (snapshot-equal? (snap c1) (snap c2)) => #f)
) ;let

;; 变量绑定一致（顺序无关）等价。
(let ((c1 (make-ctx "/ws")) (c2 (make-ctx "/ws")))
  (ctx-put-var! c1 "D" "a")
  (ctx-put-var! c1 "E" "b")
  (ctx-put-var! c2 "E" "b")
  (ctx-put-var! c2 "D" "a")
  (check (snapshot-equal? (snap c1) (snap c2)) => #t)
) ;let

;; 变量取值不一致不等价。
(let ((c1 (make-ctx "/ws")) (c2 (make-ctx "/ws")))
  (ctx-put-var! c1 "D" "a")
  (ctx-put-var! c2 "D" "b")
  (check (snapshot-equal? (snap c1) (snap c2)) => #f)
) ;let

;; 一方多绑定一个变量不等价。
(let ((c1 (make-ctx "/ws")) (c2 (make-ctx "/ws")))
  (ctx-put-var! c1 "D" "a")
  (ctx-put-var! c1 "E" "b")
  (ctx-put-var! c2 "D" "a")
  (check (snapshot-equal? (snap c1) (snap c2)) => #f)
) ;let

;; 两侧均 cwd 未知、变量同为空时等价。
(let ((c1 (make-ctx "/ws")) (c2 (make-ctx "/x")))
  (ctx-set-cwd-unknown! c1)
  (ctx-set-cwd-unknown! c2)
  (check (snapshot-equal? (snap c1) (snap c2)) => #t)
) ;let

;; 未知变量值 #f 也参与比较（一致性）。
(let ((c1 (make-ctx "/ws")) (c2 (make-ctx "/ws")))
  (ctx-put-var! c1 "D" #f)
  (ctx-put-var! c2 "D" #f)
  (check (snapshot-equal? (snap c1) (snap c2)) => #t)
) ;let

(check-report)
