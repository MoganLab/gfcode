;; questionnaire-factory 前台注册
;; question 工具的 questionnaire 命名工厂随 (gfcode app interactive app) 的
;; library 主体求值在前台会话注册，make-pi-app 即可在不显式注册的情况下解析。
;;
;; 语法
;; ----
;; (handle-extension-custom! app id "questionnaire" args)
;;
;; 参数
;; ----
;; app：交互应用实例；id：请求 ID；args：custom-ui 参数列表，
;; 形如 (list (vector->list qs))，其中 car 为题目 alist 列表。
;;
;; 返回值
;; ----
;; 未显式返回；用户完成或取消后向前台回答通道回传答案向量或 #f。

(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-state)
) ;import
(check-set-mode! 'report-failed)

;; 生产路径：未经任何显式 register-extension-component-factory! 调用，
;; 仅由 import app 触发前台注册，questionnaire 工厂即可解析并挂载组件。
;; 不在测试会话里再次注册，确保覆盖前台注册生效的真实路径。
;; args 与 questionnaire.scm %resolve-choices 约定一致：
;; (list (vector->list qs))，工厂内 list->vector (car args) 还原题目向量。

(define one-question
  (list (cons "id" "x")
    (cons "prompt" "Pick")
    (cons "label" "Q1")
    (cons "allowOther" #f)
    (cons "options" (vector (list (cons "value" "v") (cons "label" "Choice"))))
  ) ;list
) ;define

(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
      ) ;
  (handle-extension-custom! app "q1" "questionnaire" (list (list one-question)))
  (check-true (not (eq? (pi-app-active-selector app) #f)))
  ;; 取消问卷：done 回传 #f，选择器关闭
  (pi-app-handle-input! app 'escape)
  (check (chan-recv! answers 1000 #f) => #f)
  (check (pi-app-active-selector app) => #f)
) ;let*

;; 确认路径：选中第 0 项并回车，done 回传 #(0)
(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
      ) ;
  (handle-extension-custom! app "q2" "questionnaire" (list (list one-question)))
  (pi-app-handle-input! app 'enter)
  (check (chan-recv! answers 1000 #f) => #(0))
  (check (pi-app-active-selector app) => #f)
) ;let*

(check-report)
