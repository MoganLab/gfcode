;; cached-layout
;; 按终端宽度缓存折行结果的布局包装，宽度未变时直接返回缓存的向量。
;;
;; 语法
;; ----
;; (cached-layout render-lines)
;;
;; 参数
;; ----
;; render-lines : (width -> (list string ...))
;; 计算折行的过程。
;;
;; 返回值
;; ----
;; (width -> vector)
;; 接受终端宽度、返回视觉行向量的过程，结果按宽度缓存。

(import (scheme base)
  (liii check)
  (gfcode view preview)
) ;import
(check-set-mode! 'report-failed)

(let* ((calls 0)
       (layout (cached-layout
                 (lambda (w)
                   (set! calls (+ calls 1))
                   (list (string-append "w" (number->string w)))
                 ) ;lambda
               ) ;cached-layout
       ) ;layout
       ) ;bindings
  (check (vector->list (layout 10)) => '("w10"))
  (check (vector->list (layout 10)) => '("w10"))
  (check calls => 1)
  (check (vector->list (layout 20)) => '("w20"))
  (check calls => 2)
) ;let*

(check-report)
