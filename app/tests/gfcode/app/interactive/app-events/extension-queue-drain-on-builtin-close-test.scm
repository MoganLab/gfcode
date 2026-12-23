;; pi-app-poll-events!
;; 内置选择器关闭后排空扩展 UI 队列，使排队扩展请求被安装。
;;
;; 语法
;; ----
;; (pi-app-poll-events! app)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;;
;; 返回值
;; ----
;; 内置选择器（/model 等）关闭后活动选择器置空，轮询时排空扩展 UI 队列，
;; 使排在它后面的扩展请求被安装，避免扩展永久等待。无指定返回值。

(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (liii tui component)
  (gfcode app interactive app)
  (gfcode app interactive app-submit)
  (gfcode app interactive app-model)
  (gfcode app interactive app-events)
  (gfcode app interactive model-selector)
  (gfcode app interactive state)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-queue)
  (gfcode app interactive extension-ui-state)
) ;import

(check-set-mode! 'report-failed)

(define %test-models
  (list (list (cons 'provider "google")
          (cons 'id "gemini-2.5-pro")
          (cons 'name "Gemini 2.5 Pro")
          (list 'thinking-levels "medium" "high")
          (cons 'reasoning #t)
        ) ;list
  ) ;list
) ;define

(define (extension-selector? sel)
  (and (component? sel)
    (pair? (component-data sel))
    (pair? (assq 'extension-ui-request (component-data sel)))
  ) ;and
) ;define

(let* ((app (make-pi-app
              :terminal (make-virtual-terminal :width 100 :height 40)
              :handler  (lambda (a msg) #t)
              :provider "google"
              :model    "gemini-2.5-pro"
              :models   %test-models
            ) ;make-pi-app
       ) ;app
       (ch (pi-app-event-chan app))
      ) ;
  ;; 打开内置 /model 选择器（非扩展，活动选择器非空）
  (pi-app-submit! app "/model")
  (check-true (model-selector? (pi-app-active-selector app)))
  ;; 提交扩展 select 请求：内置选择器占用，请求入队
  (chan-send! ch (list 'extension_ui 'select "choose" '("one" "two")) 1000)
  (pi-app-poll-events! app)
  (check-true (model-selector? (pi-app-active-selector app)))
  (check-false (extension-selector? (pi-app-active-selector app)))
  ;; 关闭内置选择器（Escape），活动选择器置空但请求仍在队列
  (pi-app-handle-input! app 'escape)
  (check-false (pi-app-active-selector app))
  ;; 轮询排空扩展队列，排队的请求被安装
  (pi-app-poll-events! app)
  (check-true (extension-selector? (pi-app-active-selector app)))
) ;let*

(check-report)
