;; pi-app-publish-request-selection!
;; 发布一次完整请求选择快照到 request-selection-chan（latest-wins）。
;;
;; 语法
;; ----
;; (pi-app-publish-request-selection! app [model-selected?])
;;
;; 参数
;; ----
;; app : pi-app?
;; model-selected? : boolean，规划时确认 /model 传 #t，默认为 #f。
;;
;; 返回值
;; ----
;; unspecified；若有尚未消费的手动选模，快照末尾附加 model_select。
;; 后续 /thinking 或命令同步保留该标记，已消费后不重复发送。

(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive app-selection)
) ;import

(check-set-mode! 'report-failed)

;; 1. 发布一次快照：通道收到 (provider model thinking-level explicit?)
(let* ((app (make-pi-app
              :terminal (make-virtual-terminal :width 80 :height 24)
              :provider "google"
              :model    "gemini-3.8-flash"
              :available-thinking-levels '("high")
              :thinking-level            "high"
            ) ;make-pi-app
       ) ;app
      ) ;
  (pi-app-publish-request-selection! app)
  (check (chan-try-recv! (pi-app-request-selection-chan app) #f)
    =>
    '("google" "gemini-3.8-flash" "high" #f)
  ) ;check
) ;let*

;; 2. 连续发布两次：latest-wins，通道里只剩最后一项
(let* ((app (make-pi-app
              :terminal (make-virtual-terminal :width 80 :height 24)
              :provider "google"
              :model    "A"
              :available-thinking-levels '("medium")
              :thinking-level            "medium"
            ) ;make-pi-app
       ) ;app
      ) ;
  (pi-app-publish-request-selection! app)
  (%pi-app-model-set! app "B")
  (pi-app-publish-request-selection! app)
  ;; 第一次快照被排空丢弃
  (check (chan-try-recv! (pi-app-request-selection-chan app) #f)
    =>
    '("google" "B" "medium" #f)
  ) ;check
  (check (chan-try-recv! (pi-app-request-selection-chan app) #f) => #f)
) ;let*

;; 3. 通道为空时发布后再次读取为空
(let* ((app (make-pi-app
              :terminal       (make-virtual-terminal :width 80 :height 24)
              :provider       "zai"
              :model          "glm-5"
              :thinking-level "low"
            ) ;make-pi-app
       ) ;app
      ) ;
  (pi-app-publish-request-selection! app)
  (chan-try-recv! (pi-app-request-selection-chan app) #f)
  (check (chan-try-recv! (pi-app-request-selection-chan app) #f) => #f)
) ;let*

(let ((app (make-pi-app
             :terminal (make-virtual-terminal :width 80 :height 24)
             :handler  (lambda args #t)
             :provider "google"
             :model    "A"
           ) ;make-pi-app
      ) ;app
     ) ;
  (define ch (pi-app-request-selection-chan app))
  (pi-app-publish-request-selection! app #t)
  (%pi-app-model-set! app "B")
  (pi-app-publish-request-selection! app #t)
  (%pi-app-thinking-level-set! app "high")
  (%pi-app-thinking-level-explicit?-set! app #t)
  (pi-app-publish-request-selection! app)
  (check (chan-try-recv! ch #f) => '("google" "B" "high" #t model_select))
  (check (chan-try-recv! ch #f) => #f)
  (pi-app-publish-request-selection! app)
  (check (chan-try-recv! ch #f) => '("google" "B" "high" #t))
) ;let

(check-report)
