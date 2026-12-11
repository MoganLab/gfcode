;; completion-update!
;; 验证 Tab 分流到目录后端的边界。
;; 语法
;; ----
;; (completion-update! app ed trigger)
;; 参数
;; ----
;; app 为虚拟终端应用，key 为输入按键。
;; 返回值
;; ----
;; 非路径上下文不查询目录；零候选不修改输入。
(import (scheme base) (liii check) (liii tui) (gfcode app interactive app))
(check-set-mode! 'report-failed)
(let* ((calls '())
       (app
         (make-pi-app
           :terminal         (make-virtual-terminal)
           :completion-query (lambda (req) (set! calls (cons req calls)) '())
         ) ;make-pi-app
       ) ;app
       (ed (pi-app-editor app))
      ) ;
  (define (type! text)
    (editor-set-text! ed "")
    (component-handle-input ed text)
  ) ;define
  (for-each (lambda (s)
              (type! s)
              (pi-app-handle-input! app 'tab)
              (check (editor-text ed) => s)
            ) ;lambda
    '("/zzz" "/tmp/fi" "/model ")
  ) ;for-each
  (editor-set-text! ed "line\n/tmp/fi")
  (editor-set-cursor! ed 1 7)
  (pi-app-handle-input! app 'tab)
  (type! "/model src/ma")
  (check calls => '())
  (pi-app-handle-input! app 'tab)
  (check (length calls) => 1)
  (check (cdr (assoc 'reason (car calls))) => 'tab)
  (check (editor-text ed) => "/model src/ma")
  (type! "请看 /tmp/fi")
  (pi-app-handle-input! app 'tab)
  (check (length calls) => 2)
) ;let*

(check-report)
