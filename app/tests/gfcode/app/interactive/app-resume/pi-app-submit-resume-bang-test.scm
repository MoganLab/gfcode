;; pi-app-submit-resume!
;; 交互式应用处理 /resume 会话恢复命令提交。
;;
;; 语法
;; ----
;; (pi-app-submit-resume! app text)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;; text : string
;; 用户输入的命令字符串。
;;
;; 返回值
;; ------
;; any
;; 执行打开选择器或报错提示的副作用。

(import (scheme base)
  (liii check)
  (liii string)
  (liii tui)
  (liii go)
  (liii pi code core session-list)
  (gfcode app interactive app)
  (gfcode app interactive app-bash)
  (gfcode app interactive session-selector)
) ;import

(check-set-mode! 'report-failed)

;; 1. 错误用法给出 Usage 提示
(let* ((vterm (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  (pi-app-submit-resume! app "/resume invalid-arg")
  (check-true (pair? (pi-app-chat app)))
) ;let*

(define (screen-text app)
  (string-join (map strip-ansi (alt-screen-lines (pi-app-screen app))) "\n")
) ;define

(define (make-info path)
  (make-pi-session-info path "id-a" "/work" #f "2026-10-21T08:00:00.000Z"
    "2026-10-21T08:00:00.000Z" 1 "msg" "msg"
  ) ;make-pi-session-info
) ;define

;; 2. Bash 命令运行中拒绝 /resume：不开选择器、不投任务
(let* ((vterm (make-virtual-terminal :width 100 :height 40))
       (app
         (make-pi-app
           :terminal        vterm
           :resume-sessions (lambda () (values '() (lambda () '())))
         ) ;make-pi-app
       ) ;app
      ) ;
  (pi-app-run-bash! app "sleep 30")
  (check-true (pi-app-bash-running? app))
  (pi-app-submit! app "/resume")
  (check (pi-app-active-selector app) => #f)
  (check (chan-try-recv! (pi-app-jobs-chan app) #f) => #f)
  (pi-app-render! app)
  (check-true (string-contains? (screen-text app) "try /resume again later"))
) ;let*

;; 3. 选择器打开期间启动 Bash：确认时同样拒绝，不投切换任务
(let* ((info-a (make-info "/tmp/a.jsonl"))
       (vterm (make-virtual-terminal :width 100 :height 40))
       (app
         (make-pi-app
           :terminal vterm
           :resume-sessions
           (lambda () (values (list info-a) (lambda () (list info-a))))
         ) ;make-pi-app
       ) ;app
      ) ;
  (pi-app-submit! app "/resume")
  (check-true (session-selector? (pi-app-active-selector app)))
  (pi-app-run-bash! app "sleep 30")
  (check-true (pi-app-bash-running? app))
  (pi-app-handle-input! app 'enter)
  (check (pi-app-active-selector app) => #f)
  (check (chan-try-recv! (pi-app-jobs-chan app) #f) => #f)
  (pi-app-render! app)
  (check-true (string-contains? (screen-text app) "try /resume again later"))
) ;let*

(check-report)
