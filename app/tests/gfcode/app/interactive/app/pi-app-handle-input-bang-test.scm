;; pi-app-handle-input!
;; 处理终端输入按键并派发给当前激活的组件或编辑器。
;;
;; 语法
;; ----
;; (pi-app-handle-input! app key)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;; key : any
;; 终端捕获的按键事件（字符、字符串或符号）。
;;
;; 返回值
;; ------
;; boolean
;; 按键被消费且触发了状态更新时返回 #t，未消费或忽略时返回 #f。

(import (scheme base)
  (liii check)
  (liii path)
  (liii string)
  (liii tempfile)
  (liii tui)
  (gfcode app interactive app)
) ;import

(check-set-mode! 'report-failed)

;; 1. 输入普通字符并验证编辑器文本更新
(let* ((vterm (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vterm))
       (ed (pi-app-editor app))
      ) ;
  (check-true (pi-app-handle-input! app #\h))
  (check-true (pi-app-handle-input! app #\i))
  (check (editor-text ed) => "hi")
) ;let*

;; 2. 懒加载挂在按键分发上：首次 Up 翻出磁盘上最新的 user 提问，
;;    再按 Down 回到进入历史前的空草稿（不直接调用 seed 函数）
(with-temp-dir
  (lambda (root)
    (define dir (path->string (path-join root "session")))
    (path-mkdir dir :parents #t :exist-ok #t)
    (define header
      "{\"type\":\"session\",\"version\":3,\"id\":\"s1\",\"timestamp\":\"2026-12-05T10:00:00.000Z\",\"cwd\":\"/tmp\"}"
    ) ;define
    (define (user-line id text)
      (string-append "{\"type\":\"message\",\"id\":\"" id
        "\",\"parentId\":null,\"timestamp\":\"2026-12-05T10:00:01.000Z\""
        ",\"message\":{\"role\":\"user\",\"content\":\"" text "\"}}"
      ) ;string-append
    ) ;define
    (define (write-session name prompts)
      (path-write-text (path->string (path-join dir name))
        (string-append (string-join (cons header prompts) "\n") "\n")
      ) ;path-write-text
    ) ;define
    (write-session "2026-12-05T10-00-00-000Z_s-old.jsonl"
      (list (user-line "m1" "旧会话甲的提问")
        (user-line "m2" "旧会话甲的追问")
      ) ;list
    ) ;write-session
    (write-session "2026-12-06T09-00-00-000Z_s-new.jsonl"
      (list (user-line "n1" "会话乙的提问")
        (user-line "n2" "会话乙的追问")
      ) ;list
    ) ;write-session
    (let* ((app (make-pi-app
                  :terminal    (make-virtual-terminal :width 80 :height 24)
                  :handler     (lambda (a m) #t)
                  :session-dir dir
                ) ;make-pi-app
           ) ;app
           (ed (pi-app-editor app))
          ) ;
      (check (editor-history-list ed) => '())
      (check-true (pi-app-handle-input! app 'up))
      (check (editor-text ed) => "会话乙的追问")
      (check-true (pi-app-handle-input! app 'up))
      (check (editor-text ed) => "会话乙的提问")
      (check-true (pi-app-handle-input! app 'up))
      (check (editor-text ed) => "旧会话甲的追问")
      (check-true (pi-app-handle-input! app 'up))
      (check (editor-text ed) => "旧会话甲的提问")
      ;; 第五次 Up 停在最旧一条
      (check-true (pi-app-handle-input! app 'up))
      (check (editor-text ed) => "旧会话甲的提问")
      ;; Down 与 Up 严格互逆，回到进入历史前的空草稿
      (check-true (pi-app-handle-input! app 'down))
      (check (editor-text ed) => "旧会话甲的追问")
      (check-true (pi-app-handle-input! app 'down))
      (check (editor-text ed) => "会话乙的提问")
      (check-true (pi-app-handle-input! app 'down))
      (check (editor-text ed) => "会话乙的追问")
      (check-true (pi-app-handle-input! app 'down))
      (check (editor-text ed) => "")
    ) ;let*
  ) ;lambda
) ;with-temp-dir

(check-report)
