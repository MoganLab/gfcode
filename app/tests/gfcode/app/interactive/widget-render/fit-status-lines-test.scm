;; fit-status-lines
;; 规划态状态栏按终端宽度裁剪：完整文案放不下时隐藏末尾退出提示，保留模式
;; 名称与切换提示，末尾复位符补回；放得下时原样返回。其他状态行不受影响。
;;
;; 语法
;; ----
;; (fit-status-lines lines w)
;;
;; 参数
;; ----
;; lines : list，带 ANSI 配色的状态栏行列表（来自 plan-mode dim 包装）。
;; w : integer，终端显示宽度。
;;
;; 返回值
;; ----
;; list 裁剪后的行列表，长度与 lines 相同。

(import (scheme base)
  (liii check)
  (liii list)
  (liii string)
  (liii tui)
  (gfcode app interactive views theme)
  (gfcode app interactive widget-render)
) ;import
(check-set-mode! 'report-failed)

;; 对齐实现：模式名称原色，操作提示 dim，末尾复位（与 extension-ui 包装一致）

(define (dim-status text)
  (let ((idx (string-position " · " text)))
    (if (not idx)
      text
      (string-append (substring text 0 idx)
        %fg-dim
        (substring text idx (string-length text))
        %ansi-reset
      ) ;string-append
    ) ;if
  ) ;let
) ;define

(define auto-full
  "📝 plan --auto · /plan: switch to plan mode (Q&A + approval) · /plan --quit: exit plan mode"
) ;define

(define auto-narrow
  "📝 plan --auto · /plan: switch to plan mode (Q&A + approval)"
) ;define

(define plan-full
  "📝 plan · /plan --auto: plan and run without questions or approval · /plan --quit: exit plan mode"
) ;define

(define plan-narrow
  "📝 plan · /plan --auto: plan and run without questions or approval"
) ;define

;; auto 全文宽 91：宽度 91 完整，90 隐藏退出提示
(let* ((full-w (display-width auto-full)) (line (dim-status auto-full)))
  (check-true (= full-w 91))
  ;; 放得下：原样
  (check (car (fit-status-lines (list line) full-w)) => line)
  (check
    (strip-ansi (car (fit-status-lines (list line) full-w)))
    =>
    auto-full
  ) ;check
  ;; 少一列：隐藏退出提示
  (let ((cut (car (fit-status-lines (list line) (- full-w 1)))))
    (check (strip-ansi cut) => auto-narrow)
    (check-false (string-contains? (strip-ansi cut) "/plan --quit"))
    (check-true (string-ends? cut %ansi-reset))
  ) ;let
) ;let*

;; plan 全文宽 97：宽度 97 完整，96 隐藏退出提示
(let* ((full-w (display-width plan-full)) (line (dim-status plan-full)))
  (check-true (= full-w 97))
  (check
    (strip-ansi (car (fit-status-lines (list line) full-w)))
    =>
    plan-full
  ) ;check
  (let ((cut (car (fit-status-lines (list line) (- full-w 1)))))
    (check (strip-ansi cut) => plan-narrow)
    (check-false (string-contains? (strip-ansi cut) "/plan --quit"))
    (check-true (string-contains? (strip-ansi cut) "/plan --auto: plan and run"))
  ) ;let
) ;let*

;; 非 plan-mode 退出提示的状态行：宽度不足也不裁剪（无退出提示后缀）
(let* ((other "☁ extension ready") (full-w (display-width other)))
  (check (car (fit-status-lines (list other) 5)) => other)
) ;let*

;; 空列表
(check (fit-status-lines '() 80) => '())

;; 极窄宽度（<=0）：原样返回，不报错
(let ((line (dim-status auto-full)))
  (check (car (fit-status-lines (list line) 0)) => line)
) ;let

;; Review 自动模式状态栏：窄屏隐藏末尾反向切换提示，保留模式名称与轮次
(let* ((full "🔍 review --auto · round 2 · /review: switch to manual")
       (narrow "🔍 review --auto · round 2")
       (line (dim-status full))
       (full-w (display-width full))
      ) ;
  ;; 放得下：原样
  (check
    (strip-ansi (car (fit-status-lines (list line) full-w)))
    =>
    full
  ) ;check
  ;; 少一列：隐藏反向切换提示
  (let ((cut (car (fit-status-lines (list line) (- full-w 1)))))
    (check (strip-ansi cut) => narrow)
    (check-false (string-contains? (strip-ansi cut) "switch to manual"))
    (check-true (string-ends? cut %ansi-reset))
  ) ;let
) ;let*

;; Review 手动模式状态栏：窄屏隐藏反向切换提示，保留模式名称
(let* ((full "🔍 review · /review --auto: switch to auto")
       (narrow "🔍 review")
       (line (dim-status full))
       (full-w (display-width full))
      ) ;
  (check
    (strip-ansi (car (fit-status-lines (list line) full-w)))
    =>
    full
  ) ;check
  (let ((cut (car (fit-status-lines (list line) (- full-w 1)))))
    (check (strip-ansi cut) => narrow)
    (check-true (string-ends? cut %ansi-reset))
  ) ;let
) ;let*

(check-report)
