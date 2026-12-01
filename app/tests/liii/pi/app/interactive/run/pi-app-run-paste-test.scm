;; pi-app-run-paste
;; Ctrl+V 从外部系统剪贴板读取文本，并复用编辑器的粘贴处理流程。
;;
;; 语法
;; ----
;; (pi-app-run app [initial-msg] [rest-msgs] [force-exit] [clipboard-reader] [clipboard-image-reader] [clipboard-files-reader])
;;
;; 参数
;; ----
;; clipboard-reader : procedure（可选）
;; 无参调用并返回外部剪贴板文本或 #f；本测试注入模拟读取器。
;; clipboard-image-reader、clipboard-files-reader : procedure（可选）
;; 分别返回临时图片路径、逐行文件路径或 #f；文件优先于图片和文本。
;;
;; 返回值
;; ----
;; any
;; 离开 TUI 主循环时返回 #t；其他参数及返回值详见 pi-app-run。

(import (scheme base)
  (liii check)
  (liii list)
  (liii string)
  (liii tui)
  (liii pi app interactive app)
  (liii pi app interactive run)
) ;import

(check-set-mode! 'report-failed)

;; 1. 在当前光标位置插入外部剪贴板文本。
;;    注入读取器，避免测试访问开发机的真实剪贴板。
(let* ((submitted #f)
       (reads 0)
       (vt (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vt :handler (lambda (a m) (set! submitted m))))
       (ed (pi-app-editor app))
      ) ;
  (component-handle-input ed "ad")
  (component-handle-input ed 'left)
  (virtual-terminal-push-key! vt 'ctrl-v)
  (virtual-terminal-push-key! vt 'enter)
  (virtual-terminal-push-key! vt 'ctrl-d)
  (check
    (pi-app-run app
      ""
      '()
      (lambda () #f)
      (lambda () (set! reads (+ reads 1)) "bc")
      (lambda () #f)
      (lambda () #f)
    ) ;pi-app-run
    =>
    #t
  ) ;check
  (check reads => 1)
  (check submitted => "abcd")
) ;let*

;; 2. 多行外部文本沿用 bracketed paste 的换行归一化规则。
(let* ((submitted #f)
       (vt (make-virtual-terminal :width 100 :height 40))
       (app (make-pi-app :terminal vt :handler (lambda (a m) (set! submitted m))))
      ) ;
  (virtual-terminal-push-key! vt 'ctrl-v)
  (virtual-terminal-push-key! vt 'enter)
  (virtual-terminal-push-key! vt 'ctrl-d)
  (check (pi-app-run app
           ""
           '()
           (lambda () #f)
           (lambda () "外部第一行\r\n外部第二行")
           (lambda () #f)
           (lambda () #f)
         ) ;pi-app-run
    =>
    #t
  ) ;check
  (check submitted => "外部第一行\n外部第二行")
) ;let*

;; 3. 剪贴板为空或读取失败时保持原输入，并允许正常提交。
(for-each
  (lambda (clipboard-text)
    (let* ((submitted #f)
           (vt (make-virtual-terminal :width 80 :height 24))
           (app (make-pi-app :terminal vt :handler (lambda (a m) (set! submitted m))))
          ) ;
      (virtual-terminal-push-key! vt "keep")
      (virtual-terminal-push-key! vt 'ctrl-v)
      (virtual-terminal-push-key! vt 'enter)
      (virtual-terminal-push-key! vt 'ctrl-d)
      (check (pi-app-run app
               ""
               '()
               (lambda () #f)
               (lambda () clipboard-text)
               (lambda () #f)
               (lambda () #f)
             ) ;pi-app-run
        =>
        #t
      ) ;check
      (check submitted => "keep")
    ) ;let*
  ) ;lambda
  (list "" #f)
) ;for-each

;; 4. 当外部剪贴板包含图片时，Ctrl+V 优先将图片路径插入输入框
(let* ((submitted #f)
       (image-reads 0)
       (vt (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vt :handler (lambda (a m) (set! submitted m))))
      ) ;
  (virtual-terminal-push-key! vt 'ctrl-v)
  (virtual-terminal-push-key! vt 'enter)
  (virtual-terminal-push-key! vt 'ctrl-d)
  (check
    (pi-app-run app
      ""
      '()
      (lambda () #f)
      (lambda () "text-fallback")
      (lambda () (set! image-reads (+ image-reads 1)) "/tmp/pi-clipboard-123.png")
      (lambda () #f)
    ) ;pi-app-run
    =>
    #t
  ) ;check
  (check image-reads => 1)
  (check submitted => "/tmp/pi-clipboard-123.png")
) ;let*

;; 第二次粘贴时观察第一次粘贴的编辑器内容，再与 Enter 提交的消息比较。
(let* ((seen #f)
       (screen #f)
       (submitted #f)
       (reads 0)
       (image-reads 0)
       (text-reads 0)
       (paths "/tmp/A B.png\n/tmp/普通文件.txt")
       (vt (make-virtual-terminal :width 100 :height 40))
       (app (make-pi-app :terminal vt :handler (lambda (a m) (set! submitted m))))
      ) ;
  (for-each (lambda (k) (virtual-terminal-push-key! vt k))
    '(ctrl-v ctrl-v enter ctrl-d)
  ) ;for-each
  (pi-app-run app
    ""
    '()
    (lambda () #f)
    (lambda () (set! text-reads (+ text-reads 1)) #f)
    (lambda () (set! image-reads (+ image-reads 1)) #f)
    (lambda ()
      (set! reads (+ reads 1))
      (cond ((= reads 1) paths)
            (else (set! screen (virtual-terminal-screen vt))
              (set! seen (editor-text (pi-app-editor app)))
              #f
            ) ;else
      ) ;cond
    ) ;lambda
  ) ;pi-app-run
  (check
    (length (filter (lambda (line) (string-contains line "/tmp/A B.png")) screen))
    =>
    1
  ) ;check
  (check
    (length (filter (lambda (line) (string-contains line "/tmp/普通文件.txt")) screen)
    ) ;length
    =>
    1
  ) ;check
  (check seen => paths)
  (check submitted => paths)
  ;; 只有第二次（无有效文件）才读取图片和文本回退。
  (check image-reads => 1)
  (check text-reads => 1)
) ;let*
;; 相邻文本不会与文件路径拼接；Bash 模式不把路径解释为 Shell 语法。

(define (paste-between initial col paths)
  (let* ((seen #f)
         (reads 0)
         (vt (make-virtual-terminal :width 100 :height 40))
         (app (make-pi-app :terminal vt :handler (lambda (a m) #f)))
         (ed (pi-app-editor app))
        ) ;
    (component-handle-input ed initial)
    (editor-set-cursor! ed 0 col)
    (for-each (lambda (key) (virtual-terminal-push-key! vt key))
      '(ctrl-v ctrl-v ctrl-c ctrl-d)
    ) ;for-each
    (pi-app-run app
      ""
      '()
      (lambda () #f)
      (lambda () #f)
      (lambda () #f)
      (lambda ()
        (set! reads (+ reads 1))
        (if (= reads 1) paths (begin (set! seen (editor-text ed)) #f))
      ) ;lambda
    ) ;pi-app-run
    seen
  ) ;let*
) ;define
(check (paste-between "读它" 1 "/tmp/A B.png") => "读 /tmp/A B.png 它")
(check (paste-between "!ls" 3 "/tmp/A B.png\n/tmp/O'Brien")
  =>
  "!ls '/tmp/A B.png' '/tmp/O'\\''Brien'"
) ;check

(check-report)
