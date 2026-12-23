;; review-mode-switch
;; 运行期经 Review 控制通道在 /review --auto 与手动 /review 之间切换：
;; auto → manual 时停止自动修复并展示人工预览；manual → auto 时跳过预览
;; 直接按高优问题自动修复。切换在当前轮次审查完成后生效，不重复审查、
;; 不重置轮次计数。
;;
;; 语法
;; ----
;; 直接运行测试文件。
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; 所有断言通过，退出码为 0。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../view" "../guard" "../question" "../review")
    *load-path*
  ) ;append
) ;set!

(import (scheme base)
  (liii check)
  (liii list)
  (liii go)
  (liii string)
  (liii pi ai message)
  (liii pi ai abort)
  (liii pi code core extensions)
  (liii pi code core extension-result)
  (gfcode code-review flow)
  (gfcode code-review parse)
  (gfcode code-review result)
  (gfcode code-review interactive)
) ;import

(check-set-mode! 'report-failed)

(define (finding sev)
  (make-pi-review-finding sev "a.scm" 1 "bug" (string-append sev " issue"))
) ;define

(define review-findings (list (finding "CRITICAL")))

;; 排空控制通道，返回最新目标：'auto / 'manual / 'none

(define (drain-target control)
  (let loop
    ((latest 'none))
    (let ((cmd (chan-try-recv! control #f)))
      (if (and (pair? cmd) (eq? (car cmd) 'switch))
        (loop (if (cdr cmd) 'auto 'manual))
        latest
      ) ;if
    ) ;let
  ) ;let
) ;define

;; auto → manual：decide 排空控制通道发现 'manual，展示人工预览后
;; 返回 'manual，停止自动修复循环（fixes 保持 0，reviews 为 1）。
(let ((fixes 0) (reviews 0) (preview-opened 0) (control (make-chan 16)))
  (chan-try-send! control (cons 'switch #f))
  (let ((rc
          (run-code-review-auto '()
            '()
            :prepare
            (lambda (p c) (make-review-session-request #f #f "p" #f #f #f #f '("a.scm")))
            :run-review
            (lambda args (set! reviews (+ reviews 1)) (make-review-ok review-findings))
            :run-fix (lambda (round prompt) (set! fixes (+ fixes 1)) #t)
            :decide
            (lambda (round result)
              (let ((target (drain-target control)))
                (cond ((eq? target 'manual) (set! preview-opened (+ preview-opened 1)) 'manual)
                      (else #f)
                ) ;cond
              ) ;let
            ) ;lambda
            :report (lambda (kind payload) #f)
          ) ;run-code-review-auto
        ) ;rc
       ) ;
    (check rc => 0)
    (check reviews => 1)
    (check fixes => 0)
    (check preview-opened => 1)
  ) ;let
) ;let

;; 连续切换以最后一次为准：先 (switch . #t) 再 (switch . #f)，最终按手动停止
(let ((fixes 0) (reviews 0) (preview-opened 0) (control (make-chan 16)))
  (chan-try-send! control (cons 'switch #t))
  (chan-try-send! control (cons 'switch #f))
  (let ((rc
          (run-code-review-auto '()
            '()
            :prepare
            (lambda (p c) (make-review-session-request #f #f "p" #f #f #f #f '("a.scm")))
            :run-review
            (lambda args (set! reviews (+ reviews 1)) (make-review-ok review-findings))
            :run-fix (lambda (round prompt) (set! fixes (+ fixes 1)) #t)
            :decide
            (lambda (round result)
              (let ((target (drain-target control)))
                (cond ((eq? target 'manual) (set! preview-opened (+ preview-opened 1)) 'manual)
                      (else #f)
                ) ;cond
              ) ;let
            ) ;lambda
            :report (lambda (kind payload) #f)
          ) ;run-code-review-auto
        ) ;rc
       ) ;
    (check rc => 0)
    (check reviews => 1)
    (check fixes => 0)
    (check preview-opened => 1)
  ) ;let
) ;let

;; 无切换指令时保持自动模式：decide 返回 #f，继续修复直到收敛
(let ((fixes 0) (reviews 0) (control (make-chan 16)))
  (let ((rc
          (run-code-review-auto '()
            '()
            :prepare
            (lambda (p c) (make-review-session-request #f #f "p" #f #f #f #f '("a.scm")))
            :run-review
            (lambda args
              (set! reviews (+ reviews 1))
              (if (= reviews 1) (make-review-ok review-findings) (make-review-ok '()))
            ) ;lambda
            :run-fix (lambda (round prompt) (set! fixes (+ fixes 1)) #t)
            :decide  (lambda (round result) (drain-target control) #f)
            :report  (lambda (kind payload) #f)
          ) ;run-code-review-auto
        ) ;rc
       ) ;
    (check rc => 0)
    (check reviews => 2)
    (check fixes => 1)
  ) ;let
) ;let

;; manual → auto：手动 %present 排空控制通道发现 'auto 时，
;; 跳过预览直接按高优问题自动选择并发送修复提示词。
(let ((preview-opened 0) (sent-fix 0) (control (make-chan 16)))
  (pi-abort-reset!)
  (chan-try-send! control (cons 'switch #t))
  (let* ((host
           (make-extension-context
             :extra
             (list
               (cons 'ui
                 (lambda (key . args)
                   (case key
                    ((preview) (set! preview-opened (+ preview-opened 1)) #f)
                    ((select) #f)
                    (else #t)
                   ) ;case
                 ) ;lambda
               ) ;cons
               (cons 'send-user-message!
                 (lambda (prompt . rest)
                   (when (string-contains? prompt "CRITICAL")
                     (set! sent-fix (+ sent-fix 1))
                   ) ;when
                   #t
                 ) ;lambda
               ) ;cons
               (cons 'review-control-chan control)
             ) ;list
           ) ;make-extension-context
         ) ;host
         (res
           (pi-code-review-command ""
             (list (cons 'config '()) (cons 'extension-context host))
             :prepare
             (lambda (parsed cfg)
               (make-review-session-request #f #f "p" #f #f #f #f '("a.scm"))
             ) ;lambda
           ) ;pi-code-review-command
         ) ;res
         (on-finish (review-session-request-on-finish res))
         (msgs
           (list (pi-assistant-message (list (pi-text-block "{\"findings\":[{\"severity\":\"CRITICAL\",\"file\":\"a.scm\",\"line\":1,\"category\":\"bug\",\"message\":\"issue\"}]}"
                                             ) ;pi-text-block
                                       ) ;list
                   :stop-reason "stop"
                 ) ;pi-assistant-message
           ) ;list
         ) ;msgs
         (result (on-finish msgs))
        ) ;
    (check-true (review-ok? result))
    (check (pair? (review-ok-findings result)) => #t)
    ((review-ok-present result) (review-ok-findings result))
    (check preview-opened => 0)
    (check sent-fix => 1)
  ) ;let*
) ;let

;; 修复期间切换：第 1 轮自动审查后 decide 未收到切换（#f）→ 执行第 1 次修复；
;; 在修复函数内部（模拟修复进行中）向控制通道写入 (switch . #f)；
;; 下一轮审查完成后 decide 读到 'manual → 展示预览并停止，不再执行第 2 次修复。
;; 验证“当前修复不被打断、下一轮生效”。
(let ((fixes 0) (reviews 0) (preview-opened 0) (control (make-chan 16)))
  (let ((rc
          (run-code-review-auto '()
            '()
            :prepare
            (lambda (p c) (make-review-session-request #f #f "p" #f #f #f #f '("a.scm")))
            :run-review
            (lambda args (set! reviews (+ reviews 1)) (make-review-ok review-findings))
            :run-fix
            (lambda (round prompt)
              (set! fixes (+ fixes 1))
              ;; 模拟修复运行中用户输入 /review
              (chan-try-send! control (cons 'switch #f))
              #t
            ) ;lambda
            :decide
            (lambda (round result)
              (let ((target (drain-target control)))
                (cond ((eq? target 'manual) (set! preview-opened (+ preview-opened 1)) 'manual)
                      (else #f)
                ) ;cond
              ) ;let
            ) ;lambda
            :report (lambda (kind payload) #f)
          ) ;run-code-review-auto
        ) ;rc
       ) ;
    (check rc => 0)
    (check reviews => 2)
    (check fixes => 1)
    (check preview-opened => 1)
  ) ;let
) ;let

;; 修复轮次限制不因切换而重置：第 2 轮 decide 返回 'manual 后停止，
;; fixes 仍为已执行的轮数（这里用返回 #f 再切回 auto 验证计数累加而非归零）
(let ((fixes 0) (reviews 0) (control (make-chan 16)) (switched #f))
  (let ((rc
          (run-code-review-auto '()
            '()
            :prepare
            (lambda (p c) (make-review-session-request #f #f "p" #f #f #f #f '("a.scm")))
            :run-review
            (lambda args (set! reviews (+ reviews 1)) (make-review-ok review-findings))
            :run-fix (lambda (round prompt) (set! fixes (+ fixes 1)) #t)
            :decide
            (lambda (round result)
              ;; 第 1 轮不切，第 2 轮先模拟写入 (switch . #t)（保持 auto）
              ;; 第 3 轮再切到 manual
              (when (= reviews 3)
                (chan-try-send! control (cons 'switch #f))
              ) ;when
              (let ((target (drain-target control)))
                (cond ((eq? target 'manual) (set! switched #t) 'manual)
                      (else #f)
                ) ;cond
              ) ;let
            ) ;lambda
            :report (lambda (kind payload) #f)
          ) ;run-code-review-auto
        ) ;rc
       ) ;
    (check rc => 0)
    (check-true switched)
    ;; 前 2 轮各执行 1 次修复（第 3 轮审查后直接切手动），轮次累加未重置
    (check fixes => 2)
    (check reviews => 3)
  ) ;let
) ;let

(check-report)
