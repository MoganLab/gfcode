;; run-code-review-auto
;; 驱动只读审查与可写修复交替执行，直到高优问题清零或达到修复上限。
;;
;; 语法
;; ----
;; (run-code-review-auto parsed cfg . opts)
;;
;; 参数
;; ----
;; parsed : alist?
;; 审查参数。
;; cfg : alist?
;; 基础运行配置。
;; opts : keyword?
;; 测试与宿主可注入 :review-cfg、:isolate、:report、:prepare、:run-review、:run-fix。
;;
;; 返回值
;; ----
;; integer?
;; 正常收敛或达到上限返回 0；审查或修复失败返回非 0。

(import (scheme base)
  (liii check)
  (liii string)
  (liii pi code cli args query)
  (gfcode code-review flow)
  (gfcode code-review parse)
  (gfcode code-review result)
) ;import

(check-set-mode! 'report-failed)

(define (finding sev)
  (make-pi-review-finding sev "a.scm" 1 "bug" (string-append sev " issue"))
) ;define

(let ((fixes 0) (report-kinds '()))
  (let ((rc
          (run-code-review-auto '()
            '()
            :prepare
            (lambda (p c) (make-review-session-request #f #f "p" #f #f #f #f '("a.scm")))
            :run-review
            (lambda args
              (check (length args) => 4)
              (check (car args) => 1)
              (make-review-ok (list (finding "MEDIUM") (finding "INFO")))
            ) ;lambda
            :run-fix (lambda (round prompt) (set! fixes (+ fixes 1)) #t)
            :report
            (lambda (kind payload) (set! report-kinds (cons kind report-kinds)))
          ) ;run-code-review-auto
        ) ;rc
       ) ;
    (check rc => 0)
    (check fixes => 0)
    (check (reverse report-kinds) => '(review info))
  ) ;let
) ;let

(let ((fix-prompts '()) (review-calls 0))
  (let ((rc
          (run-code-review-auto '((messages "orig.scm"))
            '()
            :prepare
            (lambda (p c)
              (make-review-session-request #f #f "p" #f #f #f #f (pi-args-ref p 'messages))
            ) ;lambda
            :run-review
            (lambda args
              (set! review-calls (+ review-calls 1))
              (if (= review-calls 1)
                (make-review-ok (list (finding "CRITICAL")))
                (make-review-ok '())
              ) ;if
            ) ;lambda
            :run-fix
            (lambda (round prompt)
              (set! fix-prompts (cons prompt fix-prompts))
              (check-true (string-contains? prompt "CRITICAL"))
              #t
            ) ;lambda
            :report (lambda (kind payload) #f)
          ) ;run-code-review-auto
        ) ;rc
       ) ;
    (check rc => 0)
    (check review-calls => 2)
    (check (length fix-prompts) => 1)
  ) ;let
) ;let

(let ((prepare-calls 0) (last-msgs 'none) (fixes 0) (limit-notice #f))
  (let ((rc
          (run-code-review-auto '()
            '()
            :prepare
            (lambda (p c)
              (set! prepare-calls (+ prepare-calls 1))
              (when (> prepare-calls 1)
                (set! last-msgs (pi-args-ref p 'messages))
              ) ;when
              (make-review-session-request #f #f "p" #f #f #f #f '("a.scm"))
            ) ;lambda
            :run-review (lambda args (make-review-ok (list (finding "HIGH"))))
            :run-fix    (lambda (round prompt) (set! fixes (+ fixes 1)) #t)
            :report
            (lambda (kind payload)
              (when (and (eq? kind 'info) (string-contains? payload "maximum of 5"))
                (set! limit-notice #t)
              ) ;when
            ) ;lambda
          ) ;run-code-review-auto
        ) ;rc
       ) ;
    (check rc => 0)
    (check fixes => 5)
    (check limit-notice => #t)
    (check prepare-calls => 6)
    (check last-msgs => '("a.scm"))
  ) ;let
) ;let

(let ((review-calls 0) (fixes 0))
  (let ((rc
          (run-code-review-auto '()
            '()
            :prepare
            (lambda (p c) (make-review-session-request #f #f "p" #f #f #f #f '("a.scm")))
            :run-review
            (lambda args
              (set! review-calls (+ review-calls 1))
              (make-review-error "provider down")
            ) ;lambda
            :run-fix (lambda (round prompt) (set! fixes (+ fixes 1)) #t)
            :report  (lambda (kind payload) #f)
          ) ;run-code-review-auto
        ) ;rc
       ) ;
    (check rc => 1)
    (check review-calls => 1)
    (check fixes => 0)
  ) ;let
) ;let

(let ((review-calls 0))
  (let ((rc
          (run-code-review-auto '()
            '()
            :prepare
            (lambda (p c) (make-review-session-request #f #f "p" #f #f #f #f '("a.scm")))
            :run-review
            (lambda args
              (set! review-calls (+ review-calls 1))
              (make-review-ok (list (finding "CRITICAL")))
            ) ;lambda
            :run-fix (lambda (round prompt) #f)
            :report  (lambda (kind payload) #f)
          ) ;run-code-review-auto
        ) ;rc
       ) ;
    (check rc => 1)
    (check review-calls => 1)
  ) ;let
) ;let

(check-report)
