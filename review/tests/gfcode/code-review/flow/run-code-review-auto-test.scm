;; run-code-review-auto
;; 驱动只读审查与可写修复交替执行，直到高优问题清零或达到修复上限。
;;
;; 语法
;; ----
;; (run-code-review-auto parsed cfg)
;; (run-code-review-auto parsed cfg :review-cfg rcfg :isolate isolate :review-emit re :fix-emit fe :session-file sf :report report :prepare prepare :run-review run-review :run-fix run-fix :run-fix-round run-fix-round)
;;
;; 参数
;; ----
;; parsed : alist?
;; 审查参数。
;; cfg : alist?
;; 基础运行配置。
;; review-cfg : alist? 可选审查配置，默认使用 cfg。
;; isolate : procedure? 可选只读审查隔离窗口。
;; review-emit / fix-emit : procedure? | #f 可选审查/修复会话事件回调。
;; session-file : string? | #f 可选复用会话文件。
;; report : procedure? 可选报告回调 (kind payload)。
;; prepare : procedure? 可选变更准备函数。
;; run-review : procedure? | #f 可选审查函数 (round parsed review-cfg request)。
;; run-fix : procedure? | #f 可选两参数修复函数 (round prompt)，默认提示词不含 FIX 进度协议。
;; run-fix-round : procedure? | #f 可选单轮装饰器 (round selection run-fix)，
;; 默认调用 (run-fix round (pi-review-fix-prompt selection))，用于交互式按轮包装。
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
  (gfcode code-review fix)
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

(let ((seen '()) (fix-calls '()))
  (let ((rc
          (run-code-review-auto '()
            '()
            :prepare
            (lambda (p c) (make-review-session-request #f #f "p" #f #f #f #f '("a.scm")))
            :run-review
            (lambda args
              (if (null? seen) (make-review-ok (list (finding "HIGH"))) (make-review-ok '()))
            ) ;lambda
            :run-fix
            (lambda (round prompt)
              (check (length (cons round (list prompt))) => 2)
              (check-true (string? prompt))
              (check-false (string-contains? prompt "[FIX:"))
              (set! fix-calls (cons (cons round prompt) fix-calls))
              #t
            ) ;lambda
            :run-fix-round
            (lambda (round selection run-fix)
              (set! seen (cons (cons round selection) seen))
              (run-fix round "decorated prompt")
            ) ;lambda
            :report (lambda (kind payload) #f)
          ) ;run-code-review-auto
        ) ;rc
       ) ;
    (check rc => 0)
    (check (map car (reverse seen)) => '(1))
    (check (map car (cdar seen)) => '(1))
    (check (map car fix-calls) => '(1))
    (check (cdar fix-calls) => "decorated prompt")
  ) ;let
) ;let

(let ((fixes 0) (reviews 0))
  (run-code-review-auto '()
    '()
    :prepare
    (lambda (p c) (make-review-session-request #f #f "p" #f #f #f #f '("a.scm")))
    :run-review
    (lambda args
      (set! reviews (+ reviews 1))
      (make-review-ok (list (finding "HIGH")))
    ) ;lambda
    :run-fix (lambda (round prompt) (set! fixes (+ fixes 1)) #t)
    :run-fix-round
    (lambda (round selection run-fix)
      (run-fix round (pi-review-fix-prompt selection :progress? #t))
    ) ;lambda
    :report (lambda (kind payload) #f)
  ) ;run-code-review-auto
  (check fixes => 5)
  (check reviews => 6)
) ;let

(check-report)
