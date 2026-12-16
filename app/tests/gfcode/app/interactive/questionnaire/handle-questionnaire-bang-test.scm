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

(check-report)
