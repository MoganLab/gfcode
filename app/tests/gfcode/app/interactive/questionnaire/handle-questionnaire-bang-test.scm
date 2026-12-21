;; handle-questionnaire!
;; 在当前提问组件收集选择和文本，不把回答发送为 prompt。
;;
;; 语法
;; ----
;; (handle-questionnaire! app id reply questions)
;;
;; 参数
;; ----
;; app：TUI；id、reply：请求标识和专用通道；questions：规范化题目向量。
;;
;; 返回值
;; ----
;; 无指定返回值；完成后清除选择器并回复原通道。
(import (scheme base)
  (liii check)
  (liii go)
  (liii json)
  (liii list)
  (liii string)
  (liii tui)
  (liii tui mouse)
  (liii tui clipboard)
  (gfcode app interactive app)
  (gfcode app interactive questionnaire)
) ;import
(check-set-mode! 'report-failed)

(define (view-of app)
  (string-join (map strip-ansi (component-render (pi-app-active-selector app) 80))
    "\n"
  ) ;string-join
) ;define
(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
       (a (make-chan 1))
       (b (make-chan 1))
       (qs (string->json "[{\"label\":\"颜色\",\"prompt\":\"Color?\",\"options\":[{\"label\":\"Blue\",\"description\":\"cool\"}],\"allowOther\":false},{\"label\":\"理由\",\"prompt\":\"Why?\",\"options\":[],\"allowOther\":true}]"
           ) ;string->json
       ) ;qs
      ) ;
  (define (view)
    (string-join (map strip-ansi (component-render (pi-app-active-selector app) 80))
      "\n"
    ) ;string-join
  ) ;define
  (define (copy-rows first last)
    (let-values (((frame _) (pi-app-frame-lines app)))
      (define (row text)
        (list-index (lambda (line) (string-contains? (strip-ansi line) text)) frame)
      ) ;define
      (let ((start (row first)) (end (row last)))
        (check-true (and (integer? start) (integer? end)))
        (when (and start end)
          (let* ((lines (take (drop frame start) (+ 1 (- end start))))
                 (text
                   (string-join
                     (map (lambda (line) (string-trim-right (strip-ansi line))) lines)
                     "\n"
                   ) ;string-join
                 ) ;text
                 (copied (osc52-copy-sequence text))
                ) ;
            (for-each (lambda (type col y)
                        (pi-app-handle-input! app (make-mouse-event type 'left col y))
                      ) ;lambda
              '(press drag release)
              '(0 79 79)
              (list start end end)
            ) ;for-each
            (check-true
              (and (member copied (virtual-terminal-raw (pi-app-term app))) #t)
            ) ;check-true
          ) ;let*
        ) ;when
      ) ;let
    ) ;let-values
  ) ;define
  (handle-questionnaire! app "a" a qs)
  (let* ((lines (map strip-ansi (component-render (pi-app-active-selector app) 60)))
         (frame (car lines))
        ) ;
    (check frame => (car (reverse lines)))
    (check (string-contains? frame "────") => #t)
    (check (string-contains? (string-join lines "\n") "cool") => #t)
  ) ;let*
  (handle-questionnaire! app "b" b qs)
  (check (chan-try-recv! b #f) => '("b" #f))
  (check-true (string-contains? (view) "□ 颜色"))
  (check-true (string-contains? (view) "1. Blue\n     cool"))
  (copy-rows "□ 颜色" "Esc cancel")
  (check-true (pi-app-selection-active? app))
  (pi-app-handle-input! app 'ctrl-c)
  (check-false (chan-try-recv! a #f))
  (pi-app-handle-input! app 'enter)
  (check-false (pi-app-selection-active? app))
  (check-true (string-contains? (view) "■ 颜色"))
  (pi-app-handle-input! app 'enter)
  (check-true (string-contains? (view) "Your answer:"))
  (for-each (lambda (k) (pi-app-handle-input! app k)) '(enter #\x #\y))
  (copy-rows "Your answer:" "xy")
  (pi-app-handle-input! app #\z)
  (pi-app-handle-input! app 'enter)
  (check-true (string-contains? (view) "颜色: Blue"))
  (check-true (string-contains? (view) "理由: (wrote) xyz"))
  (copy-rows "颜色: Blue" "理由: (wrote) xyz")
  (pi-app-handle-input! app 'enter)
  (check-false (pi-app-selection-active? app))
  (check (chan-try-recv! a #f) => '("a" #(0 "xyz")))
  (check (pi-app-active-selector app) => #f)
  (handle-questionnaire! app "c" a qs)
  (pi-app-handle-input! app 'ctrl-c)
  (check (chan-try-recv! a #f) => '("c" #f))
) ;let*

;; 中文输入法光标定位回归：选择自定义回答框后，隐藏硬件光标必须跟随
;; 回答框插入点，否则 IME 预编辑文本（preedit）与候选窗错位。
(let* ((vterm (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vterm))
       (reply (make-chan 1))
       (qs (string->json "[{\"label\":\"Q\",\"prompt\":\"P?\",\"options\":[],\"allowOther\":true}]"
           ) ;string->json
       ) ;qs
      ) ;
  (handle-questionnaire! app "cursor" reply qs)
  ;; 进入唯一的自定义回答框
  (pi-app-handle-input! app 'enter)
  (pi-app-render! app)
  ;; 空输入框：硬件光标位于回答输入行起始（列 0）
  (check (terminal-cursor vterm) => '(0 18))
  ;; 输入中文“中”后，硬件光标右移 2 列（全角字符占 2 列）
  (pi-app-handle-input! app #\中)
  (pi-app-render! app)
  (check (terminal-cursor vterm) => '(2 18))
  ;; 输入中文“文”后，硬件光标右移至列 4
  (pi-app-handle-input! app #\文)
  (pi-app-render! app)
  (check (terminal-cursor vterm) => '(4 18))
  ;; 退出回答框后，主编辑器光标恢复正常，问卷结束
  (pi-app-handle-input! app 'escape)
) ;let*

;; 中英混排、光标移动与删除：硬件光标按显示宽度（ASCII 1 列、CJK 2 列）跟随。
(let* ((vterm (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vterm))
       (reply (make-chan 1))
       (qs (string->json "[{\"label\":\"Q\",\"prompt\":\"P?\",\"options\":[],\"allowOther\":true}]"
           ) ;string->json
       ) ;qs
      ) ;
  (handle-questionnaire! app "mix" reply qs)
  (pi-app-handle-input! app 'enter)
  (for-each (lambda (k) (pi-app-handle-input! app k)) '(#\a #\b #\中 #\文))
  (pi-app-render! app)
  ;; “ab中文”：列 = 1 + 1 + 2 + 2 = 6
  (check (terminal-cursor vterm) => '(6 18))
  ;; 左移 1 次：光标停在“文”前，列 4
  (pi-app-handle-input! app 'left)
  (pi-app-render! app)
  (check (terminal-cursor vterm) => '(4 18))
  ;; 再左移 1 次：光标停在“中”前，列 2
  (pi-app-handle-input! app 'left)
  (pi-app-render! app)
  (check (terminal-cursor vterm) => '(2 18))
  ;; 右移 1 次：光标回到“文”前，列 4
  (pi-app-handle-input! app 'right)
  (pi-app-render! app)
  (check (terminal-cursor vterm) => '(4 18))
  ;; 退格删除光标左侧的“中”，文本变“ab文”，光标停在“文”前列 2
  (pi-app-handle-input! app 'backspace)
  (pi-app-render! app)
  (check (terminal-cursor vterm) => '(2 18))
  ;; 取消后选择器关闭，主编辑器接管光标（行不再是问卷回答行）
  (pi-app-handle-input! app 'escape)
  (check-false (pi-app-active-selector app))
) ;let*

;; 窄终端折行：长中文输入触发自动折行后，硬件光标跟随折行后的视觉行。
(let* ((vterm (make-virtual-terminal :width 10 :height 24))
       (app (make-pi-app :terminal vterm))
       (reply (make-chan 1))
       (qs (string->json "[{\"label\":\"Q\",\"prompt\":\"P?\",\"options\":[],\"allowOther\":true}]"
           ) ;string->json
       ) ;qs
      ) ;
  (handle-questionnaire! app "wrap" reply qs)
  (pi-app-handle-input! app 'enter)
  (for-each (lambda (k) (pi-app-handle-input! app k)) '(#\中 #\文 #\a))
  (pi-app-render! app)
  ;; “中文a”在 10 列宽内折行后光标在第三视觉行第 5 列
  (check (terminal-cursor vterm) => '(5 16))
  (pi-app-handle-input! app 'escape)
) ;let*

;; 多问题切换：在第二个问题的回答框中输入，光标位于该回答框所在视觉行。
(let* ((vterm (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vterm))
       (reply (make-chan 1))
       (qs (string->json "[{\"label\":\"颜色\",\"prompt\":\"Color?\",\"options\":[{\"label\":\"Blue\",\"description\":\"cool\"}],\"allowOther\":false},{\"label\":\"理由\",\"prompt\":\"Why?\",\"options\":[],\"allowOther\":true}]"
           ) ;string->json
       ) ;qs
      ) ;
  (handle-questionnaire! app "multi" reply qs)
  ;; 第一个问题仅一个固定选项，Enter 选中后自动跳到第二个问题
  (pi-app-handle-input! app 'enter)
  ;; 第二个问题只有自定义回答框（idx 已为 0），Enter 进入输入
  (pi-app-handle-input! app 'enter)
  (pi-app-handle-input! app #\中)
  (pi-app-render! app)
  ;; 回答框在第二问题页中，硬件光标位于该回答框插入点
  (check (terminal-cursor vterm) => '(2 18))
  (pi-app-handle-input! app 'escape)
) ;let*

;; 输入模式 Esc 返回选择模式：进入自定义回答框后按 Esc 应放弃输入并回到
;; 选项列表，而不是取消整个问卷。
(let* ((vterm (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vterm))
       (reply (make-chan 1))
       (qs (string->json "[{\"label\":\"颜色\",\"prompt\":\"Color?\",\"options\":[{\"label\":\"Blue\",\"description\":\"cool\"}],\"allowOther\":true}]"
           ) ;string->json
       ) ;qs
      ) ;
  (handle-questionnaire! app "escback" reply qs)
  ;; 进入自定义回答框
  (pi-app-handle-input! app 'down)
  (pi-app-handle-input! app 'enter)
  (check-true (string-contains? (view-of app) "Your answer:"))
  ;; Esc 返回选择模式：放弃输入，问卷仍激活
  (pi-app-handle-input! app 'escape)
  (check-false (eq? (pi-app-active-selector app) #f))
  (check-false (chan-try-recv! reply #f))
  (check-false (string-contains? (view-of app) "Your answer:"))
  ;; 返回后可重新选择固定选项并正常提交
  (pi-app-handle-input! app 'up)
  (pi-app-handle-input! app 'enter)
  (check (chan-try-recv! reply #f) => '("escback" #(0)))
) ;let*

;; 已输入文字未提交时 Esc 放弃输入返回选择模式，后续可重新进入输入并提交。
(let* ((vterm (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vterm))
       (reply (make-chan 1))
       (qs (string->json "[{\"label\":\"颜色\",\"prompt\":\"Color?\",\"options\":[{\"label\":\"Blue\"}],\"allowOther\":true}]"
           ) ;string->json
       ) ;qs
      ) ;
  (handle-questionnaire! app "escdiscard" reply qs)
  (pi-app-handle-input! app 'down)
  (pi-app-handle-input! app 'enter)
  (for-each (lambda (k) (pi-app-handle-input! app k)) '(#\x #\y))
  ;; Esc 放弃 xy，返回选择模式
  (pi-app-handle-input! app 'escape)
  (check-false (chan-try-recv! reply #f))
  (check-false (string-contains? (view-of app) "Your answer:"))
  ;; 重新进入输入框，输入并提交
  (pi-app-handle-input! app 'enter)
  (pi-app-handle-input! app #\z)
  (pi-app-handle-input! app 'enter)
  (check (chan-try-recv! reply #f) => '("escdiscard" #("z")))
) ;let*

;; 多题问卷：第二题输入模式 Esc 返回选择后，第一题答案仍保留，可正常提交。
(let* ((vterm (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vterm))
       (reply (make-chan 1))
       (qs (string->json "[{\"label\":\"颜色\",\"prompt\":\"Color?\",\"options\":[{\"label\":\"Blue\"}],\"allowOther\":false},{\"label\":\"理由\",\"prompt\":\"Why?\",\"options\":[],\"allowOther\":true}]"
           ) ;string->json
       ) ;qs
      ) ;
  (handle-questionnaire! app "multiback" reply qs)
  ;; 第一题选中 Blue 后自动跳到第二题
  (pi-app-handle-input! app 'enter)
  ;; 第二题进入自定义输入
  (pi-app-handle-input! app 'enter)
  (pi-app-handle-input! app #\a)
  ;; Esc 返回第二题选择模式（放弃 a）
  (pi-app-handle-input! app 'escape)
  (check-false (chan-try-recv! reply #f))
  ;; 返回提交页，第一题答案仍为 Blue
  (pi-app-handle-input! app 'right)
  (check-true (string-contains? (view-of app) "■ 颜色"))
  (check-true (string-contains? (view-of app) "理由: Unanswered"))
  ;; 回到第二题重新输入并提交
  (pi-app-handle-input! app 'left)
  (pi-app-handle-input! app 'enter)
  (pi-app-handle-input! app #\b)
  (pi-app-handle-input! app 'enter)
  ;; 提交
  (pi-app-handle-input! app 'right)
  (pi-app-handle-input! app 'enter)
  (check (chan-try-recv! reply #f) => '("multiback" #(0 "b")))
) ;let*

;; 纯文本单题：无预设选项时 Esc 仍取消整个问卷（不返回选择模式）。
(let* ((vterm (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vterm))
       (reply (make-chan 1))
       (qs (string->json "[{\"label\":\"Q\",\"prompt\":\"P?\",\"options\":[],\"allowOther\":true}]"
           ) ;string->json
       ) ;qs
      ) ;
  (handle-questionnaire! app "purecancel" reply qs)
  (pi-app-handle-input! app 'enter)
  (pi-app-handle-input! app #\x)
  ;; 纯文本单题 Esc 取消整个问卷
  (pi-app-handle-input! app 'escape)
  (check-false (pi-app-active-selector app))
  (check (chan-try-recv! reply #f) => '("purecancel" #f))
) ;let*

(check-report)
