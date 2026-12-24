;; pi-app-submit-model!
;; 执行 pi-app-submit-model! 操作并更新状态。
;;
;; 语法
;; ----
;; (pi-app-submit-model! ...)
;;
;; 参数
;; ----
;; 详见语法说明。
;;
;; 返回值
;; ----
;; unspecified
;; 返回值未指定。
;; Review 活动（review-active? 为真）时切换模型同样立即清除页脚 model-override，并在选择快照中携带 model_select 标记。

(import (scheme base)
  (liii check)
  (liii go)
  (liii string)
  (liii list)
  (liii tui)
  (liii pi agent queue)
  (gfcode app interactive app)
  (gfcode app interactive app-model)
  (gfcode app interactive app-events)
  (gfcode app interactive model-selector)
  (gfcode app interactive extension-ui)
  (gfcode app interactive state)
) ;import

(check-set-mode! 'report-failed)

(define %test-models
  (list (list (cons 'provider "google")
          (cons 'id "gemini-2.5-pro")
          (cons 'name "Gemini 2.5 Pro")
          (list 'thinking-levels "medium" "high")
          (cons 'reasoning #t)
        ) ;list
    (list (cons 'provider "google")
      (cons 'id "gemini-3-flash-preview")
      (cons 'name "Gemini 3 Flash Preview")
      (list 'thinking-levels "medium" "high")
      (cons 'reasoning #t)
    ) ;list
    (list (cons 'provider "zai")
      (cons 'id "glm-5")
      (cons 'name "GLM 5")
      (list 'thinking-levels "medium" "high")
      (cons 'reasoning #t)
    ) ;list
    (list (cons 'provider "google")
      (cons 'id "text-bison-99")
      (cons 'name "Fake No Reasoning")
      (cons 'reasoning #f)
    ) ;list
  ) ;list
) ;define

(define (make-test-app . kwargs)
  (apply make-pi-app
    (append (list
              :terminal (make-virtual-terminal :width 100 :height 40)
              :handler  (lambda (a msg) #t)
              :provider "google"
              :model    "gemini-2.5-pro"
              :models   %test-models
              :available-thinking-levels '("medium" "high")
              :thinking-level            "high"
              :default-thinking-level    "medium"
            ) ;list
      kwargs
    ) ;append
  ) ;apply
) ;define

;; /model 打开模型选择器（编辑器失焦），Escape 取消恢复输入。
(let ((app (make-test-app)))
  (pi-app-submit! app "/model")
  (check-true (model-selector? (pi-app-active-selector app)))
  (check-false (editor-focused? (pi-app-editor app)))
  (pi-app-render! app)
  (let ((plain
          (string-join (map strip-ansi (alt-screen-lines (pi-app-screen app))) "\n")
        ) ;plain
       ) ;
    (check-true (string-contains? plain "Model"))
    (check-true (string-contains? plain "✓ gemini-2.5-pro"))
  ) ;let
  (pi-app-handle-input! app 'escape)
  (check (pi-app-active-selector app) => #f)
  (check-true (editor-focused? (pi-app-editor app)))
) ;let

;; 选择器内搜索 + Enter 切换（跨 provider）。
(let ((app (make-test-app)))
  (pi-app-submit! app "/model")
  (pi-app-handle-input! app "glm")
  (pi-app-handle-input! app 'enter)
  (check (pi-app-model app) => "glm-5")
  (check (pi-app-provider app) => "zai")
  (check (pi-app-active-selector app) => #f)
) ;let

;; /model <id> 精确匹配直接切换：
;; - 编辑器清空、footer 显示新 provider/model
;; - 会话卡片提示 "Model: <id>"
;; - job 携带 (msg thinking-level provider model-id)
;; - thinking 回退到默认级别（对齐上游 _getThinkingLevelForModelSwitch）
(let ((app (make-test-app)))
  (pi-app-submit! app "/model glm-5")
  (check (pi-app-model app) => "glm-5")
  (check (pi-app-provider app) => "zai")
  (check (editor-text (pi-app-editor app)) => "")
  (check (pi-app-thinking-level app) => "medium")
  (pi-app-render! app)
  (let ((plain
          (string-join (map strip-ansi (alt-screen-lines (pi-app-screen app))) "\n")
        ) ;plain
       ) ;
    (check-true (string-contains? plain "Model: glm-5"))
    (check-true (string-contains? plain "(zai) glm-5"))
  ) ;let
  (check (%pi-app-job-payload app "hi") => '("hi" "medium" "zai" "glm-5" #f))
) ;let

;; provider/id 复合引用与大小写不敏感精确匹配；前缀与模型不匹配时回退选择器。
(let ((app (make-test-app)))
  (pi-app-submit! app "/model zai/glm-5")
  (check (pi-app-model app) => "glm-5")
) ;let
(let ((app (make-test-app)))
  (pi-app-submit! app "/model GLM-5")
  (check (pi-app-model app) => "glm-5")
) ;let
(let ((app (make-test-app)))
  (pi-app-submit! app "/model google/glm-5")
  (check-true (model-selector? (pi-app-active-selector app)))
) ;let

;; /model <未知> 回退选择器并预填搜索词（对齐上游 showModelSelector(searchTerm)）。
(let ((app (make-test-app)))
  (pi-app-submit! app "/model unknown-model")
  (check-true (model-selector? (pi-app-active-selector app)))
  (check (editor-text (model-selector-search (pi-app-active-selector app)))
    =>
    "unknown-model"
  ) ;check
) ;let

;; /fast 与 /best 快捷切换：从模型目录精确匹配 all-in-one/<id>，
;; 一次回车即切换，不打开选择器；不持久化默认模型。

(define %aio-models
  (append %test-models
    (list (list (cons 'provider "all-in-one")
            (cons 'id "fast")
            (cons 'name "Fast")
            (cons 'reasoning #t)
          ) ;list
      (list (cons 'provider "all-in-one")
        (cons 'id "best")
        (cons 'name "Best")
        (cons 'reasoning #t)
      ) ;list
    ) ;list
  ) ;append
) ;define

(define (make-aio-app . kwargs)
  (apply make-pi-app
    (append (list
              :terminal (make-virtual-terminal :width 100 :height 40)
              :handler  (lambda (a msg) #t)
              :provider "google"
              :model    "gemini-2.5-pro"
              :models   %aio-models
              :available-thinking-levels '("medium" "high")
              :thinking-level            "high"
              :default-thinking-level    "medium"
            ) ;list
      kwargs
    ) ;append
  ) ;apply
) ;define

;; /fast 精确匹配 all-in-one/fast，立即切换且不开选择器。
(let ((app (make-aio-app)))
  (pi-app-submit! app "/fast")
  (check (pi-app-provider app) => "all-in-one")
  (check (pi-app-model app) => "fast")
  (check (pi-app-active-selector app) => #f)
  (check (editor-text (pi-app-editor app)) => "")
  (pi-app-render! app)
  (let ((plain
          (string-join (map strip-ansi (alt-screen-lines (pi-app-screen app))) "\n")
        ) ;plain
       ) ;
    (check-true (string-contains? plain "Model: fast"))
  ) ;let
  ;; all-in-one 伪模型不投递 model_change
  (check (chan-try-recv! (pi-app-jobs-chan app) #f) => #f)
  ;; 请求选择快照为 all-in-one/fast
  (check (chan-try-recv! (pi-app-request-selection-chan app) #f)
    =>
    '("all-in-one" "fast" #f #f)
  ) ;check
) ;let

;; /best 精确匹配 all-in-one/best。
(let ((app (make-aio-app)))
  (pi-app-submit! app "/best")
  (check (pi-app-provider app) => "all-in-one")
  (check (pi-app-model app) => "best")
  (check (pi-app-active-selector app) => #f)
) ;let

;; 目标链未配置时提示用 gf pi config 配置，保持当前模型，不开选择器。
(let ((app (make-test-app)))
  (pi-app-submit! app "/fast")
  (check (pi-app-provider app) => "google")
  (check (pi-app-model app) => "gemini-2.5-pro")
  (check (pi-app-active-selector app) => #f)
  (check (pi-app-flash-message app)
    =>
    "all-in-one/fast is not configured. Run gf pi config to configure it."
  ) ;check
) ;let

;; /fast 与 /best 不被 /model 回退为选择器，也不被当作普通消息提交。
(let ((app (make-test-app)))
  (pi-app-submit! app "/best")
  (check (pi-app-provider app) => "google")
  (check (pi-app-flash-message app)
    =>
    "all-in-one/best is not configured. Run gf pi config to configure it."
  ) ;check
) ;let

;; 请求进行中通过 /fast 快捷切换也立即生效。
(let ((app (make-aio-app :supports-thinking #t)))
  (pi-queue-set-busy! (pi-app-queue app))
  (pi-app-submit! app "/fast")
  (pi-app-render! app)
  (let ((plain
          (string-join (map strip-ansi (alt-screen-lines (pi-app-screen app))) "\n")
        ) ;plain
       ) ;
    (check-true (string-contains? plain "Model: fast"))
  ) ;let
  (check (chan-try-recv! (pi-app-request-selection-chan app) #f)
    =>
    '("all-in-one" "fast" #f #f)
  ) ;check
) ;let

;; 模型不提供 thinkingLevelMap 的列表条目不可推导档位。
(let ((app (make-test-app)))
  (check (pi-app-thinking-level app) => "high")
  (check (pi-app-available-thinking-levels app) => '("medium" "high"))
  (check (pi-app-supports-thinking? app) => #t)
  (pi-app-submit! app "/model text-bison-99")
  (check (pi-app-supports-thinking? app) => #f)
  (check (pi-app-thinking-level app) => #f)
  (check (pi-app-available-thinking-levels app) => '())
  (pi-app-render! app)
  (let ((plain
          (string-join (map strip-ansi (alt-screen-lines (pi-app-screen app))) "\n")
        ) ;plain
       ) ;
    (check-true (string-contains? plain "text-bison-99"))
    (check-false (string-contains? plain "thinking off"))
  ) ;let
) ;let

;; Ctrl+S 选择并保存默认模型：触发 on-save-model 回调，卡片提示 Default model。

(define saved-model '())
(let ((app
        (make-test-app
          :on-save-model
          (lambda (p m) (set! saved-model (cons (cons p m) saved-model)))
        ) ;make-test-app
      ) ;app
     ) ;
  (pi-app-submit! app "/model")
  (pi-app-handle-input! app "glm")
  (pi-app-handle-input! app 'ctrl-s)
  (check saved-model => '(("zai" . "glm-5")))
  (check (pi-app-model app) => "glm-5")
  (check (pi-app-active-selector app) => #f)
  (pi-app-render! app)
  (check-true
    (string-contains?
      (string-join (map strip-ansi (alt-screen-lines (pi-app-screen app))) "\n")
      "Default model: zai/glm-5"
    ) ;string-contains?
  ) ;check-true
) ;let

;; 会话内 shift+tab 循环使用切换后的可用级别（非 reasoning 模型只剩 off）。
(let ((app (make-test-app)))
  (pi-app-submit! app "/model text-bison-99")
  (check (pi-app-cycle-thinking! app) => #f)
) ;let

;; 请求进行中通过 /model 切换模型（立即生效）：
;; - TUI 正文立即显示“Model: glm-5”（不再延迟到本轮结束）
;; - 右下角立即显示新模型 (zai) glm-5 • medium，无“旧模型 -> 新模型”箭头
;; - request-selection-chan 收到完整选择快照 (zai glm-5 medium #f)
;; - 请求结束后（agent_settled）不追加二次“已经切换到”提示
(let ((app (make-test-app :supports-thinking #t)))
  (pi-queue-set-busy! (pi-app-queue app))
  (pi-app-submit! app "/model zai/glm-5")
  (pi-app-render! app)
  (let ((plain
          (string-join (map strip-ansi (alt-screen-lines (pi-app-screen app))) "\n")
        ) ;plain
       ) ;
    (check-true (string-contains? plain "Model: glm-5"))
    (check-true (string-contains? plain "(zai) glm-5 • medium"))
    (check-false (string-contains? plain "本轮结束之后"))
    (check-false (string-contains? plain "->"))
  ) ;let
  (check (chan-try-recv! (pi-app-request-selection-chan app) #f)
    =>
    '("zai" "glm-5" "medium" #f)
  ) ;check
  (chan-send! (pi-app-event-chan app) '(agent_settled #f) 1000)
  (pi-app-poll-events! app)
  (let ((plain
          (string-join (map strip-ansi (alt-screen-lines (pi-app-screen app))) "\n")
        ) ;plain
       ) ;
    (check-false (string-contains? plain "已经切换到"))
    (check-true (string-contains? plain "(zai) glm-5 • medium"))
    (check-false (string-contains? plain "->"))
  ) ;let
) ;let

;; 请求进行中连续两次切换模型（A -> B -> C）：立即显示 C，request-selection
;; 通道 latest-wins 只保留 C；结束后不追加二次提示
(let ((app (make-test-app :supports-thinking #t)))
  (pi-queue-set-busy! (pi-app-queue app))
  (pi-app-submit! app "/model zai/glm-5")
  (pi-app-submit! app "/model google/gemini-3-flash-preview")
  (pi-app-render! app)
  (let ((plain
          (string-join (map strip-ansi (alt-screen-lines (pi-app-screen app))) "\n")
        ) ;plain
       ) ;
    (check-true (string-contains? plain "Model: gemini-3-flash-preview"))
    (check-true (string-contains? plain "(google) gemini-3-flash-preview • medium")
    ) ;check-true
    (check-false (string-contains? plain "本轮结束之后"))
    (check-false (string-contains? plain "->"))
  ) ;let
  ;; latest-wins：通道里只剩最后一项 C（B 被排空丢弃）
  (check (chan-try-recv! (pi-app-request-selection-chan app) #f)
    =>
    '("google" "gemini-3-flash-preview" "medium" #f)
  ) ;check
  (chan-send! (pi-app-event-chan app) '(agent_settled #f) 1000)
  (pi-app-poll-events! app)
  (let ((plain
          (string-join (map strip-ansi (alt-screen-lines (pi-app-screen app))) "\n")
        ) ;plain
       ) ;
    (check-false (string-contains? plain "已经切换到"))
    (check-false (string-contains? plain "->"))
  ) ;let
) ;let

;; 请求进行中切换后再切回原请求模型（A -> B -> A）：立即显示 A，无箭头、无提示
(let ((app (make-test-app :supports-thinking #t)))
  (pi-queue-set-busy! (pi-app-queue app))
  (pi-app-submit! app "/model zai/glm-5")
  (pi-app-submit! app "/model google/gemini-2.5-pro")
  (pi-app-render! app)
  (let ((plain
          (string-join (map strip-ansi (alt-screen-lines (pi-app-screen app))) "\n")
        ) ;plain
       ) ;
    (check-false (string-contains? plain "->"))
    (check-true (string-contains? plain "Model: gemini-2.5-pro"))
  ) ;let
  (chan-send! (pi-app-event-chan app) '(agent_settled #f) 1000)
  (pi-app-poll-events! app)
  (let ((plain
          (string-join (map strip-ansi (alt-screen-lines (pi-app-screen app))) "\n")
        ) ;plain
       ) ;
    (check-false (string-contains? plain "已经切换到"))
    (check-false (string-contains? plain "->"))
  ) ;let
) ;let


(let ((app (make-test-app :supports-thinking #t)))
  (%pi-app-review-active?-set! app #t)
  (handle-extension-ui! app 'model-override "all-in-one" "best")
  (pi-app-render! app)
  (check-true
    (string-contains?
      (string-join (map strip-ansi (alt-screen-lines (pi-app-screen app))) "\n")
      "all-in-one/best"
    ) ;string-contains?
  ) ;check-true
  (pi-app-submit! app "/model zai/glm-5")
  (pi-app-render! app)
  (let ((plain
          (string-join (map strip-ansi (alt-screen-lines (pi-app-screen app))) "\n")
        ) ;plain
       ) ;
    (check-true (string-contains? plain "(zai) glm-5"))
    (check-false (string-contains? plain "all-in-one/best"))
  ) ;let
  (let ((sel (chan-try-recv! (pi-app-request-selection-chan app) #f)))
    (check (take sel 2) => '("zai" "glm-5"))
    (check-true (and (memq 'model_select sel) #t))
  ) ;let
  (%pi-app-review-active?-set! app #f)
) ;let

(check-report)
