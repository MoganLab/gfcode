;; /plan --do
;; 手动预览已保存的计划并进入决策菜单；无计划时只提示，不调用模型、不执行。
;;
;; 语法
;; ----
;; (make-plan-session ctx flag (auto #f))
;;
;; 参数
;; ----
;; ctx : extension-context
;; flag : boolean 是否以规划态启动。
;;
;; 返回值
;; ----
;; /plan --do 在规划态已有计划时复用预览 + 决策问卷链路；无已保存计划时
;; 经 ui 'notify 提示“No plan has been generated yet.”；执行态提示用
;; 无参数 /plan 回看；普通态不进入规划态、只提示。

(set! *load-path* (append '("../code" "../agent" "../ai") *load-path*))
(import (scheme base)
  (liii check)
  (liii pi ai message)
  (liii pi code core extensions)
  (gfcode plan-mode lifecycle)
) ;import
(check-set-mode! 'report-failed)

;; /plan --do：规划态已有计划时手动预览并进入决策菜单，选择 Stay（索引 2）保持规划态
(let* ((active '("edit" "read" "extra"))
       (sends '())
       (previews 0)
       (questionnaires 0)
       (notice #f)
       (extra
         (list (cons 'branch-entries (lambda () '()))
           (cons 'get-active-tools (lambda () active))
           (cons 'set-active-tools! (lambda (names) (set! active names)))
           (cons 'append-state! (lambda args #t))
           (cons 'send-message!
             (lambda args (set! sends (append sends (list (car args)))))
           ) ;cons
           (cons 'send-user-message! (lambda args #t))
           (cons 'ui
             (lambda (key . args)
               (case key
                ((preview) (set! previews (+ previews 1)) #t)
                ((custom)
                 (and (equal? (car args) "questionnaire")
                   (set! questionnaires (+ questionnaires 1))
                   #(2)
                 ) ;and
                ) ;
                ((notify) (set! notice (car args)))
                (else #f)
               ) ;case
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;extra
       (handler (make-plan-session (make-extension-context :extra extra) #t))
      ) ;
  ;; 先生成一份计划（预览 + 问卷选 Stay，保持规划态）
  (handler 'agent_end
    (list
      (cons 'messages
        (list (pi-assistant-message (list (pi-text-block "Plan:\n1. Inspect file"))))
      ) ;cons
    ) ;list
  ) ;handler
  (check previews => 1)
  (check questionnaires => 1)
  ;; /plan --do：再次预览并进入决策菜单（选 Stay）
  (handler 'toggle "--do")
  (check previews => 2)
  (check questionnaires => 2)
  (check-true (equal? active '("edit" "read")))
  ;; 不发送任务正文或执行消息
  (check sends => '())
) ;let*

;; /plan --do：规划态尚无计划时只提示，不预览、不弹问卷、不执行
(let* ((active '("edit" "read" "extra"))
       (previews 0)
       (questionnaires 0)
       (notice #f)
       (extra
         (list (cons 'branch-entries (lambda () '()))
           (cons 'get-active-tools (lambda () active))
           (cons 'set-active-tools! (lambda (names) (set! active names)))
           (cons 'append-state! (lambda args #t))
           (cons 'send-message! (lambda args #t))
           (cons 'send-user-message! (lambda args #t))
           (cons 'ui
             (lambda (key . args)
               (case key
                ((preview) (set! previews (+ previews 1)) #t)
                ((custom)
                 (and (equal? (car args) "questionnaire")
                   (set! questionnaires (+ questionnaires 1))
                   #f
                 ) ;and
                ) ;
                ((notify) (set! notice (car args)))
                (else #f)
               ) ;case
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;extra
       (handler (make-plan-session (make-extension-context :extra extra) #t))
      ) ;
  (handler 'toggle "--do")
  (check previews => 0)
  (check questionnaires => 0)
  (check notice => "No plan has been generated yet.")
  (check-true (equal? active '("edit" "read")))
) ;let*

;; /plan --do 在普通态（未进入规划）：提示无计划，不切换模式
(let* ((active '("edit" "read" "extra"))
       (previews 0)
       (notice #f)
       (extra
         (list (cons 'branch-entries (lambda () '()))
           (cons 'get-active-tools (lambda () active))
           (cons 'set-active-tools! (lambda (names) (set! active names)))
           (cons 'append-state! (lambda args #t))
           (cons 'send-message! (lambda args #t))
           (cons 'send-user-message! (lambda args #t))
           (cons 'ui
             (lambda (key . args)
               (case key
                ((preview) (set! previews (+ previews 1)) #t)
                ((notify) (set! notice (car args)))
                (else #f)
               ) ;case
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;extra
       (handler (make-plan-session (make-extension-context :extra extra) #f))
      ) ;
  (handler 'toggle "--do")
  (check previews => 0)
  (check notice => "No plan has been generated yet.")
  ;; 不进入规划态
  (check-true (equal? active '("edit" "read" "extra")))
) ;let*

(check-report)
