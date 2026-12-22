;; plan-path
;; --path 输出文件：CLI --path 与 TUI /plan --path 将有效计划 Markdown 由代码
;; 直接写入指定 .md 文件，不走 write 工具，不受 planning 态 guard 写边界限制。
;;
;; 语法
;; ----
;; (make-plan-session ctx flag (auto #f) (plan-path #f))
;;
;; 参数
;; ----
;; ctx : extension-context
;; flag : boolean 是否以规划态启动。
;; auto : boolean 可选，自动模式。
;; plan-path : string 可选，输出文件路径；相对路径按会话工作目录解析。
;;
;; 返回值
;; ----
;; 接受有效计划后把完整 Markdown 写入 plan-path；后续有效计划覆盖同一文件。
;; /plan --path xxx.md 只设置输出路径，不切换模式、不退出、不发送任务；已有
;; 计划时立即写入新路径。非法路径（空或非 .md 后缀）只提示，不改当前路径。
;; 输出文件由代码直接写入，可位于工作区、临时目录或其他可写位置，不受
;; planning 态 guard 限制。退出规划或执行完成后保留该文件。

(set! *load-path* (append '("../code" "../agent" "../ai") *load-path*))
(import (scheme base)
  (liii check)
  (liii path)
  (only (liii path)
    path->string
    path-read-text
    path-unlink
    path-dir?
    path-join
    path-temp-dir
    path-exists?
    path-mkdir
    path-rmdir
  ) ;only
  (liii string)
  (liii go)
  (liii pi ai message)
  (liii pi code core extensions)
  (gfcode plan-mode lifecycle)
) ;import
(check-set-mode! 'report-failed)

(define (path-session entries path . cwd-opt)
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
      path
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

;; CLI --path：接受有效计划后写入指定 .md 文件，工作区路径亦可写入。
(let*-values (((out-dir) (path->string (path-join (path-temp-dir) "gf-plan-path-ws")))
              ((setup)
               (unless (path-exists? (path out-dir))
                 (path-mkdir (path out-dir) :parents #t :exist-ok #t)
               ) ;unless
              ) ;
              ((target) (path->string (path-join out-dir "plan.md")))
              ((handler notifies previews questionnaires) (path-session '() target))
             ) ;
  (finish-turn handler "# 计划\n\nPlan:\n1. Inspect")
  (check (path-read-text (path target)) => "# 计划\n\nPlan:\n1. Inspect")
  ;; 后续有效计划覆盖同一文件
  (finish-turn handler "Plan:\n1. Refined")
  (check (path-read-text (path target)) => "Plan:\n1. Refined")
  ;; 退出规划后文件仍保留
  (handler 'toggle "--quit")
  (check-true (path-exists? (path target)))
  (path-unlink target)
  (when (path-dir? (path out-dir))
    (path-rmdir out-dir)
  ) ;when
) ;let*-values

;; TUI /plan --path xxx.md：只设置输出路径，不切换模式、不发送任务。
;; 尚无计划时不写文件，等待下次有效计划生成。
(let*-values (((out-dir) (path->string (path-join (path-temp-dir) "gf-plan-path-tui")))
              ((setup)
               (unless (path-exists? (path out-dir))
                 (path-mkdir (path out-dir) :parents #t :exist-ok #t)
               ) ;unless
              ) ;
              ((target) (path->string (path-join out-dir "out.md")))
              ((handler notifies previews questionnaires) (path-session '() #f))
             ) ;
  (handler 'toggle (string-append "--path " target))
  ;; 仅设置路径，不退出规划态
  (check-true (string=? (car (notifies))
                (string-append "Plan will be written to " target ".")
              ) ;string=?
  ) ;check-true
  ;; 尚无计划：不创建文件
  (check-false (path-exists? (path target)))
  ;; 生成有效计划后写入新路径
  (finish-turn handler "Plan:\n1. Do")
  (check (path-read-text (path target)) => "Plan:\n1. Do")
  (path-unlink target)
  (when (path-dir? (path out-dir))
    (path-rmdir out-dir)
  ) ;when
) ;let*-values

;; /plan --path 重新指定路径：已有计划时立即写入新路径。
(let*-values (((out-dir) (path->string (path-join (path-temp-dir) "gf-plan-path-reswitch")))
              ((setup)
               (unless (path-exists? (path out-dir))
                 (path-mkdir (path out-dir) :parents #t :exist-ok #t)
               ) ;unless
              ) ;
              ((a) (path->string (path-join out-dir "a.md")))
              ((b) (path->string (path-join out-dir "b.md")))
              ((handler notifies previews questionnaires) (path-session '() a))
             ) ;
  (finish-turn handler "Plan:\n1. First")
  (check (path-read-text (path a)) => "Plan:\n1. First")
  ;; 切换输出路径：已有计划立即写入新路径
  (handler 'toggle (string-append "--path " b))
  (check (path-read-text (path b)) => "Plan:\n1. First")
  ;; 后续有效计划写入新路径
  (finish-turn handler "Plan:\n1. Second")
  (check (path-read-text (path b)) => "Plan:\n1. Second")
  (path-unlink a)
  (path-unlink b)
  (when (path-dir? (path out-dir))
    (path-rmdir out-dir)
  ) ;when
) ;let*-values

;; /plan --path 非法路径：空或非 .md 后缀只提示，不改当前路径与状态。
(let*-values (((out-dir) (path->string (path-join (path-temp-dir) "gf-plan-path-invalid")))
              ((setup)
               (unless (path-exists? (path out-dir))
                 (path-mkdir (path out-dir) :parents #t :exist-ok #t)
               ) ;unless
              ) ;
              ((target) (path->string (path-join out-dir "ok.md")))
              ((handler notifies previews questionnaires) (path-session '() target))
             ) ;
  (finish-turn handler "Plan:\n1. Saved")
  ;; --path 空参数：提示错误，不改当前路径
  (handler 'toggle "--path ")
  (check-true (string=? (car (notifies)) "--path requires a .md file."))
  ;; --path 非 .md：提示错误
  (handler 'toggle "--path notes.txt")
  (check-true (string=? (car (notifies)) "--path requires a .md file."))
  ;; 原路径仍有效：后续计划继续写入原路径
  (finish-turn handler "Plan:\n1. Again")
  (check (path-read-text (path target)) => "Plan:\n1. Again")
  (path-unlink target)
  (when (path-dir? (path out-dir))
    (path-rmdir out-dir)
  ) ;when
) ;let*-values

;; --path 嵌套目录：父目录由代码按需创建。
(let*-values (((out-dir) (path->string (path-join (path-temp-dir) "gf-plan-path-nested")))
              ((setup) (when (path-exists? (path out-dir)) (path-rmdir out-dir)))
              ((target) (path->string (path-join out-dir "sub" "deep" "plan.md")))
              ((handler notifies previews questionnaires) (path-session '() target))
             ) ;
  (finish-turn handler "Plan:\n1. Build")
  (check (path-read-text (path target)) => "Plan:\n1. Build")
  (path-unlink target)
  (when (path-dir? (path (path-join out-dir "sub" "deep")))
    (path-rmdir (path->string (path-join out-dir "sub" "deep")))
  ) ;when
  (when (path-dir? (path (path-join out-dir "sub")))
    (path-rmdir (path->string (path-join out-dir "sub")))
  ) ;when
  (when (path-dir? (path out-dir))
    (path-rmdir out-dir)
  ) ;when
) ;let*-values

;; 普通回复（无有效 Plan: 区块）不写文件。
(let*-values (((out-dir) (path->string (path-join (path-temp-dir) "gf-plan-path-no-plan")))
              ((setup)
               (unless (path-exists? (path out-dir))
                 (path-mkdir (path out-dir) :parents #t :exist-ok #t)
               ) ;unless
              ) ;
              ((target) (path->string (path-join out-dir "plan.md")))
              ((handler notifies previews questionnaires) (path-session '() target))
             ) ;
  (finish-turn handler "Still investigating the codebase")
  (check-false (path-exists? (path target)))
  (when (path-dir? (path out-dir))
    (path-rmdir out-dir)
  ) ;when
) ;let*-values

;; 相对路径按会话工作目录解析，而不是进程工作目录

(define (check-relative-paths)
  (let* ((session-dir (path->string (path-join (path-temp-dir) "gf-plan-path-rel-cwd")))
         (sub-dir (path-join session-dir "sub"))
        ) ;
    (path-mkdir (path session-dir) :parents #t :exist-ok #t)
    (let*-values (((cli-expected)
                   (path->string (path-resolve (path-join session-dir "sub" "cli.md")))
                  ) ;
                  ((tui-expected) (path->string (path-resolve (path-join session-dir "tui.md"))))
                  ((cli-handler cli-notifies previews questionnaires)
                   (path-session '() "sub/cli.md" session-dir)
                  ) ;
                 ) ;
      (finish-turn cli-handler "Plan:\n1. CliRelative")
      (check (path-read-text (path cli-expected)) => "Plan:\n1. CliRelative")
      (check-false (path-exists? (path "sub/cli.md")))
      (path-unlink (path cli-expected))
      (path-rmdir sub-dir)
      (let-values (((tui-handler tui-notifies previews questionnaires)
                    (path-session '() #f session-dir)
                   ) ;
                  ) ;
        (tui-handler 'toggle "--path tui.md")
        (check (car (tui-notifies))
          =>
          (string-append "Plan will be written to " tui-expected ".")
        ) ;check
        (finish-turn tui-handler "Plan:\n1. TuiRelative")
        (check (path-read-text (path tui-expected)) => "Plan:\n1. TuiRelative")
        (check-false (path-exists? (path "tui.md")))
        (path-unlink (path tui-expected))
      ) ;let-values
    ) ;let*-values
    (path-rmdir (path session-dir))
  ) ;let*
) ;define

(check-relative-paths)

(check-report)
