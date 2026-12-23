;; plan-path 移除回归
;; --path 自动写入已移除：make-plan-session 不再接受 plan-path 参数，接受有效
;; 计划后不再自动写入文件；保存改由预览后菜单的 Save plan.md as: 主动触发
;; （见 make-plan-session-test.scm 的 Save 测试与 app plan-save 组件测试）。
;;
;; 语法
;; ----
;; (make-plan-session ctx flag (auto #f))
;;
;; 参数
;; ----
;; ctx : extension-context
;; flag : boolean 是否以规划态启动。
;; auto : boolean 可选，自动模式。
;;
;; 返回值
;; ----
;; 接受有效计划后不写入任何外部文件；退出规划或执行完成后也不保留输出文件。
;; /plan --path xxx.md 不再被识别（--path 落入任务正文或被忽略），不切换模式、
;; 不退出、不设置输出路径。

(set! *load-path* (append '("../code" "../agent" "../ai") *load-path*))
(import (scheme base)
  (liii check)
  (liii path)
  (only (liii path)
    path->string
    path-read-text
    path-dir?
    path-join
    path-temp-dir
    path-exists?
    path-mkdir
    path-rmdir
    path
  ) ;only
  (liii string)
  (liii go)
  (liii pi ai message)
  (liii pi code core extensions)
  (gfcode plan-mode lifecycle)
) ;import
(check-set-mode! 'report-failed)

(define (path-session entries . cwd-opt)
  (define session-cwd (if (pair? cwd-opt) (car cwd-opt) #f))
  (define notifies '())
  (define previews 0)
  (define questionnaires 0)
  (define extra
    (list (cons 'branch-entries (lambda () entries))
      (cons 'get-active-tools (lambda () '("read" "edit")))
      (cons 'set-active-tools! (lambda args #t))
      (cons 'append-state! (lambda args #t))
      (cons 'send-message! (lambda args #t))
      (cons 'send-user-message! (lambda args #t))
      (cons 'ui
        (lambda (key . args)
          (case key
           ((notify) (set! notifies (append notifies (list (car args)))))
           ((preview) (set! previews (+ previews 1)) #t)
           ((custom)
            (and (equal? (car args) "questionnaire")
              (begin
                (set! questionnaires (+ questionnaires 1))
                #(2)
              ) ;begin
            ) ;and
           ) ;
           (else #f)
          ) ;case
        ) ;lambda
      ) ;cons
    ) ;list
  ) ;define
  (define handler
    (make-plan-session (if session-cwd
                         (make-extension-context #f session-cwd #f #f extra)
                         (make-extension-context :extra extra)
                       ) ;if
      #t
      #f
    ) ;make-plan-session
  ) ;define
  (values handler
    (lambda () notifies)
    (lambda () previews)
    (lambda () questionnaires)
  ) ;values
) ;define

(define (finish-turn handler text)
  (let ((msg (pi-assistant-message (list (pi-text-block text)) :stop-reason "stop")))
    (handler 'agent_end (list (cons 'messages (list msg))))
  ) ;let
) ;define

;; 接受有效计划后不再自动写入任何外部文件（--path 已移除）。
(let*-values (((out-dir) (path->string (path-join (path-temp-dir) "gf-plan-removed-ws")))
              ((target) (path->string (path-join out-dir "plan.md")))
              ((handler notifies previews questionnaires) (path-session '() #f))
             ) ;
  (when (path-exists? (path out-dir))
    (path-mkdir (path out-dir) :parents #t :exist-ok #t)
  ) ;when
  (finish-turn handler "# 计划\n\nPlan:\n1. Inspect")
  ;; 不创建输出文件
  (check-false (path-exists? (path target)))
  ;; 后续有效计划也不写文件
  (finish-turn handler "Plan:\n1. Refined")
  (check-false (path-exists? (path target)))
  (when (path-dir? (path out-dir))
    (path-rmdir out-dir)
  ) ;when
) ;let*-values

;; /plan --path xxx.md 不再被识别为路径设置：--path 作为任务正文发送，
;; 不切换模式、不退出、不写文件。
(let*-values (((out-dir) (path->string (path-join (path-temp-dir) "gf-plan-removed-tui")))
              ((handler notifies previews questionnaires) (path-session '() #f))
             ) ;
  (handler 'toggle "--path notes.md")
  ;; 不写文件
  (check-false (path-exists? (path out-dir)))
) ;let*-values

(check-report)
