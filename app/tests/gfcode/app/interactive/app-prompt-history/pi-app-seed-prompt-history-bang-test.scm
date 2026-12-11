;; pi-app-seed-prompt-history!
;; 把会话目录里的 user 提问灌进编辑器历史，让 Arrow Up 能翻到跨会话提问。
;;
;; 语法
;; ----
;; (pi-app-seed-prompt-history! app)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;;
;; 返回值
;; ----
;; boolean
;; 首次调用完成灌入流程返回 #t（:session-dir 为 #f 时不读盘、历史不变）；
;; 已灌过则直接返回 #f，不再读盘，编辑器历史保持不变（幂等）。
;;
;; 顺序口径：新到旧。本进程已提交的提问排最前，其后是会话目录里各文件的
;; 提问（文件按文件名降序，文件内按出现位置逆序）；磁盘里与内存重复的文本
;; 只保留内存那一份，不出现相邻重复。(liii tui) 不导出 entries 的写访问器，
;; 编辑器原有的内存条目无法删除，重推后它们留在历史最旧端。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii path)
  (liii shutil)
  (liii string)
  (liii tempfile)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive app-prompt-history)
  (gfcode app interactive state)
) ;import

(check-set-mode! 'report-failed)

(define HEADER
  "{\"type\":\"session\",\"version\":3,\"id\":\"s1\",\"timestamp\":\"2026-12-05T10:00:00.000Z\",\"cwd\":\"/tmp\"}"
) ;define

(define (user-line id text)
  (string-append "{\"type\":\"message\",\"id\":\"" id
    "\",\"parentId\":null,\"timestamp\":\"2026-12-05T10:00:01.000Z\""
    ",\"message\":{\"role\":\"user\",\"content\":\"" text "\"}}"
  ) ;string-append
) ;define

(define (write-session file prompts)
  (let loop
    ((rest prompts) (index 0) (acc (list HEADER)))
    (if (null? rest)
      (path-write-text file (string-append (string-join (reverse acc) "\n") "\n"))
      (loop (cdr rest)
        (+ index 1)
        (cons (user-line (string-append "m" (number->string index)) (car rest)) acc)
      ) ;loop
    ) ;if
  ) ;let
) ;define

(define (make-app dir)
  (make-pi-app
    :terminal    (make-virtual-terminal :width 80 :height 24)
    :handler     (lambda (a m) #t)
    :session-dir dir
  ) ;make-pi-app
) ;define

(with-temp-dir
  (lambda (root)
    (define dir (path->string (path-join root "session")))
    (path-mkdir dir :parents #t :exist-ok #t)
    (define (local name)
      (path->string (path-join dir name))
    ) ;define
    (write-session (local "2026-12-05T10-00-00-000Z_s-old.jsonl")
      '("旧会话甲的提问" "旧会话甲的追问")
    ) ;write-session
    (write-session (local "2026-12-06T09-00-00-000Z_s-new.jsonl")
      '("会话乙的提问" "会话乙的追问")
    ) ;write-session

    ;; 1. 两个会话文件的提问按新到旧灌入
    (let* ((app (make-app dir)) (ed (pi-app-editor app)))
      (check (pi-app-session-dir app) => dir)
      (check (pi-app-prompt-history-seeded? app) => #f)
      (check (pi-app-seed-prompt-history! app) => #t)
      (check (pi-app-prompt-history-seeded? app) => #t)
      (check (editor-history-list ed)
        =>
        '("会话乙的追问" "会话乙的提问" "旧会话甲的追问"
          "旧会话甲的提问")
      ) ;check
    ) ;let*

    ;; 2. 本进程已提交的内存条目仍排在最前；与磁盘重复的文本只保留内存一份
    (let* ((app (make-app dir)) (ed (pi-app-editor app)) (hist (editor-history ed)))
      (history-push! hist "会话乙的追问")
      (history-push! hist "本进程新提交的提问")
      (check (pi-app-seed-prompt-history! app) => #t)
      ;; 内存条目在前、磁盘条目在后（新到旧）；原有的内存条目留在最旧端
      (check (editor-history-list ed)
        =>
        '("本进程新提交的提问" "会话乙的追问"
          "会话乙的提问" "旧会话甲的追问" "旧会话甲的提问"
          "本进程新提交的提问" "会话乙的追问")
      ) ;check
      ;; 磁盘里与内存重复的文本不再重复入栈：没有相邻重复
      (let loop
        ((rest (editor-history-list ed)) (prev #f))
        (cond ((null? rest) (check-true #t))
              ((equal? prev (car rest)) (check-false #t))
              (else (loop (cdr rest) (car rest)))
        ) ;cond
      ) ;let
    ) ;let*

    ;; 3. 幂等：第二次调用不改变历史，且不再读盘（先删掉会话目录）
    (let* ((app (make-app dir)) (ed (pi-app-editor app)))
      (pi-app-seed-prompt-history! app)
      (let ((before (editor-history-list ed)))
        (rmtree dir)
        (check (pi-app-seed-prompt-history! app) => #f)
        (check (editor-history-list ed) => before)
      ) ;let
    ) ;let*

    ;; 4. :session-dir 为 #f 时不读盘、历史不变
    (let* ((app (make-pi-app
                  :terminal (make-virtual-terminal :width 80 :height 24)
                  :handler  (lambda (a m) #t)
                ) ;make-pi-app
           ) ;app
           (ed (pi-app-editor app))
          ) ;
      (check (pi-app-session-dir app) => #f)
      (check (pi-app-seed-prompt-history! app) => #t)
      (check (editor-history-list ed) => '())
      (check (pi-app-seed-prompt-history! app) => #f)
      (check (editor-history-list ed) => '())
    ) ;let*
  ) ;lambda
) ;with-temp-dir

(check-report)
