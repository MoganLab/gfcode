;; handle-extension-ui! preview
;; 只读 Markdown 预览：滚动、翻页、Enter 继续。plan.md 与 Code Review 预览
;; 不可取消（Esc/Ctrl+C 被忽略），其他预览 Esc/ctrl-c 返回 #f。
;;
;; 语法
;; ----
;; (handle-extension-ui! app 'preview title lines)
;;
;; 参数
;; ----
;; app：交互应用；title 为预览标题；lines 为已按行拆分的预览内容。
;;
;; 返回值
;; ----
;; #t；Enter 返回 #t。plan.md 与 Code Review 预览忽略 Esc/Ctrl+C，只能 Enter 继续；
;; 其他预览 Esc/ctrl-c 返回 #f 并关闭选择器。
;; Markdown 预览使用流式解析，不受 128 行与 16KB 的全量解析限制。直接从行流收集正文，保留原文空行；解析失败时以纯文本显示。
;; j/k 与 ↑↓ 等价、空格与 PgDn 等价；可视高度按终端行数自适应。
;; 高度档位三态：plan.md 默认 auto（半屏放得下则半屏、否则全屏，终端尺寸变化重判）；
;; Tab 后转为手动在半屏/全屏两档切换，关闭重开恢复 auto；其它预览默认半屏。
;; plan.md 全屏隐藏应用页脚，正文按 chrome 精确计算（60×30 body=21，其它全屏 body=18）；滚动按视觉行计量、停在末页、底部不补空白（详见 preview-scroll）。

(import (scheme base)
  (liii check)
  (liii go)
  (liii list)
  (liii string)
  (liii tui)
  (liii tui component)
  (gfcode app interactive views theme)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-state)
  (gfcode app interactive render)
  (liii pi code utils shell)
) ;import
(check-set-mode! 'report-failed)

(let* ((vt (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (lines (map (lambda (n) (format #f "Line ~D of the plan" n)) (iota 40 1)))
      ) ;
  (handle-extension-ui! app 'preview "plan.md" lines)
  (check-true (component? (pi-app-active-selector app)))
  ;; 渲染包含标题与首行
  (let ((rendered (component-render (pi-app-active-selector app) 60)))
    (check-true (any (lambda (l) (string-contains? l "plan.md")) rendered))
    (check-true (any (lambda (l) (string-contains? l "Line 1 of the plan")) rendered)
    ) ;check-true
    (check-true (any (lambda (l) (string-contains? l "scroll")) rendered))
  ) ;let
  ;; 向下滚动后，首行不再可见，可见范围指示器递增
  (component-handle-input (pi-app-active-selector app) 'down)
  (component-handle-input (pi-app-active-selector app) 'down)
  (let ((rendered (component-render (pi-app-active-selector app) 60)))
    (check-false (any (lambda (l) (string-contains? l "Line 1 of the plan")) rendered)
    ) ;check-false
    (check-true (any (lambda (l) (string-contains? l "Line 3 of the plan")) rendered)
    ) ;check-true
  ) ;let
  ;; page-down 跳一整页；page-up 回退不越界
  (component-handle-input (pi-app-active-selector app) 'page-down)
  (component-handle-input (pi-app-active-selector app) 'page-up)
  ;; Enter 继续，返回 #t 并关闭选择器
  (component-handle-input (pi-app-active-selector app) 'enter)
  (check (pi-app-active-selector app) => #f)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

(let* ((vt (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
      ) ;
  (handle-extension-ui! app 'preview "plan.md" '("only one line"))
  ;; plan.md 预览不可取消：Esc/Ctrl+C 被忽略，Enter 继续
  (component-handle-input (pi-app-active-selector app) 'escape)
  (check-true (component? (pi-app-active-selector app)))
  (check (chan-try-recv! answers 'missing) => 'missing)
  (component-handle-input (pi-app-active-selector app) 'ctrl-c)
  (check (chan-try-recv! answers 'missing) => 'missing)
  (component-handle-input (pi-app-active-selector app) 'enter)
  (check (pi-app-active-selector app) => #f)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

;; 已有选择器激活时，新的 preview 请求立即以 #f 应答，不抢占当前交互
(let* ((vt (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
      ) ;
  (handle-extension-ui! app 'select "first" '("a" "b"))
  (handle-extension-ui! app 'preview "plan.md" '("line"))
  (check (chan-try-recv! answers 'missing) => #f)
  ;; 仍保留最初的选择器
  (check-true (component? (pi-app-active-selector app)))
) ;let*

;; height 30：半屏 target=max(6,15)=15 → body=6；plan.md 全屏隐藏应用页脚 body=21；其它全屏 body=18

(define (visible-count comp width)
  (let ((rendered (component-render comp width)))
    (length (filter (lambda (l) (string-contains? l "of the plan")) rendered))
  ) ;let
) ;define

(define (total-lines comp width)
  (length (component-render comp width))
) ;define
;; 全屏滚动到接近底部：渲染总行数与首屏一致
(let* ((vt (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (lines (map (lambda (n) (format #f "Line ~D of the plan" n)) (iota 40 1)))
      ) ;
  (handle-extension-ui! app 'preview "plan.md" lines)
  (check (visible-count (pi-app-active-selector app) 60) => 21)
  (define comp (pi-app-active-selector app))
  (define base-total (total-lines comp 60))
  (component-handle-input comp 'page-down)
  (component-handle-input comp 'page-down)
  (component-handle-input comp 'down)
  (component-handle-input comp 'down)
  ;; 末页停在最后 21 行正文，不补空行，总行数恒定。
  (check (total-lines comp 60) => base-total)
  (let ((rendered (component-render comp 60)))
    (check-true (any (lambda (l) (string-contains? l "Line 40 of the plan")) rendered)
    ) ;check-true
    (check-true (any (lambda (l) (string-contains? l "40/40 lines")) rendered))
  ) ;let
  (component-handle-input comp 'enter)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

;; 半屏滚动到接近底部（手动切到半屏）：渲染总行数与首屏一致，高度不随 j/↓ 变化
(let* ((vt (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (lines (map (lambda (n) (format #f "Line ~D of the plan" n)) (iota 40 1)))
      ) ;
  (handle-extension-ui! app 'preview "plan.md" lines)
  (component-handle-input (pi-app-active-selector app) 'tab)
  (define comp (pi-app-active-selector app))
  (check (visible-count comp 60) => 6)
  (define base-total (total-lines comp 60))
  ;; 连续 page-down 与 down 滚到接近底部（最后一行可见）
  (component-handle-input comp 'page-down)
  (component-handle-input comp 'page-down)
  (component-handle-input comp 'page-down)
  (component-handle-input comp 'page-down)
  (component-handle-input comp 'page-down)
  (component-handle-input comp 'page-down)
  (component-handle-input comp 'page-down)
  (component-handle-input comp 'down)
  (check (total-lines comp 60) => base-total)
  ;; 末尾内容可见，indicator 占位行显示合计
  (let ((rendered (component-render comp 60)))
    (check-true (any (lambda (l) (string-contains? l "Line 40 of the plan")) rendered)
    ) ;check-true
    (check-true (any (lambda (l) (string-contains? l "40/40 lines")) rendered))
  ) ;let
  (component-handle-input comp 'enter)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

;; 短内容首屏即全部可见：indicator 占位行仍在，滚动后高度不变
(let* ((vt (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (lines '("only one" "two" "three"))
      ) ;
  (handle-extension-ui! app 'preview "plan.md" lines)
  (define comp (pi-app-active-selector app))
  (define base-total (total-lines comp 60))
  ;; 全部内容可见时 indicator 显示合计占位，而非滚动范围
  (check-true (any (lambda (l) (string-contains? l "3/3 lines")) (component-render comp 60))
  ) ;check-true
  (component-handle-input comp 'down)
  (component-handle-input comp 'down)
  (check (total-lines comp 60) => base-total)
  (component-handle-input comp 'enter)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

;; Tab 切换半屏/全屏后再滚动：两档高度各自恒定
(let* ((vt (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (lines (map (lambda (n) (format #f "Line ~D of the plan" n)) (iota 40 1)))
      ) ;
  (handle-extension-ui! app 'preview "plan.md" lines)
  (define comp (pi-app-active-selector app))
  ;; auto 默认全屏（40 行），记录全屏基线
  (check (visible-count comp 60) => 21)
  (define full-total (total-lines comp 60))
  ;; Tab 切到半屏，记录半屏基线
  (component-handle-input comp 'tab)
  (check (visible-count comp 60) => 6)
  (define half-total (total-lines comp 60))
  (check-true (> full-total half-total))
  ;; 半屏滚动到底部，总行数不变
  (component-handle-input comp 'page-down)
  (component-handle-input comp 'page-down)
  (component-handle-input comp 'down)
  (check (total-lines comp 60) => half-total)
  ;; 切回全屏，总行数回到全屏基线
  (component-handle-input comp 'tab)
  (check (total-lines comp 60) => full-total)
  (component-handle-input comp 'down)
  (component-handle-input comp 'down)
  (check (total-lines comp 60) => full-total)
  (component-handle-input comp 'enter)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

;; 小终端下半屏 body 不低于 1 行（target 保底 6 → body=max(1,-3)=1 实际负，保底 1）
(let* ((vt (make-virtual-terminal :width 60 :height 8))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (lines (map (lambda (n) (format #f "Line ~D of the plan" n)) (iota 20 1)))
      ) ;
  (handle-extension-ui! app 'preview "plan.md" lines)
  (check (visible-count (pi-app-active-selector app) 60) => 1)
  (component-handle-input (pi-app-active-selector app) 'enter)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

;; j/k 与方向键等价：j 下移、k 上移（字符按键按字符串到达）
(let* ((vt (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (lines (map (lambda (n) (format #f "Line ~D of the plan" n)) (iota 40 1)))
      ) ;
  (handle-extension-ui! app 'preview "plan.md" lines)
  ;; 40 行自动全屏，plan.md 全屏 body=21
  (check (visible-count (pi-app-active-selector app) 60) => 21)
  ;; j 下移两次后首行不再可见、第三行可见
  (component-handle-input (pi-app-active-selector app) "j")
  (component-handle-input (pi-app-active-selector app) "j")
  (let ((rendered (component-render (pi-app-active-selector app) 60)))
    (check-false (any (lambda (l) (string-contains? l "Line 1 of the plan")) rendered)
    ) ;check-false
    (check-true (any (lambda (l) (string-contains? l "Line 3 of the plan")) rendered)
    ) ;check-true
  ) ;let
  ;; k 上移一次回退一行（offset 1，可见 Line 2）；再 k 回到首行可见
  (component-handle-input (pi-app-active-selector app) "k")
  (let ((rendered (component-render (pi-app-active-selector app) 60)))
    (check-true (any (lambda (l) (string-contains? l "Line 2 of the plan")) rendered)
    ) ;check-true
  ) ;let
  (component-handle-input (pi-app-active-selector app) "k")
  (let ((rendered (component-render (pi-app-active-selector app) 60)))
    (check-true (any (lambda (l) (string-contains? l "Line 1 of the plan")) rendered)
    ) ;check-true
  ) ;let
  ;; 已到首行时 k 不越界（仍留首行）
  (component-handle-input (pi-app-active-selector app) "k")
  (let ((rendered (component-render (pi-app-active-selector app) 60)))
    (check-true (any (lambda (l) (string-contains? l "Line 1 of the plan")) rendered)
    ) ;check-true
  ) ;let
  (component-handle-input (pi-app-active-selector app) 'enter)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

;; 全屏预览接近终端高度：overlay 接管时 transcript-height 可为 0，
;; 帧内包含预览上边框（含 ─ 边框字符），不超出终端高度
(let* ((vt (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (lines (map (lambda (n) (format #f "Line ~D of the plan" n)) (iota 40 1)))
      ) ;
  (handle-extension-ui! app 'preview "plan.md" lines)
  ;; 40 行自动全屏（plan.md 全屏 body=21）
  (check (visible-count (pi-app-active-selector app) 60) => 21)
  (let-values (((frame cur-pos) (pi-app-frame-lines app)))
    ;; 帧内含预览上边框（含 ─ 边框字符）
    (check-true (any (lambda (l) (string-contains? l "───")) frame))
    ;; 全屏预览隐藏应用页脚，帧不超出终端高度
    (check-true (<= (length frame) 30))
  ) ;let-values
  (component-handle-input (pi-app-active-selector app) 'enter)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

;; 非 plan.md 预览（如 Code Review）保持默认半屏，Tab 在半屏/全屏两档切换
(let* ((vt (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (lines (map (lambda (n) (format #f "Line ~D of the plan" n)) (iota 40 1)))
      ) ;
  (handle-extension-ui! app 'preview "Code Review" lines)
  ;; 40 行但非 plan.md，默认半屏
  (check (visible-count (pi-app-active-selector app) 60) => 6)
  (component-handle-input (pi-app-active-selector app) 'tab)
  (check (visible-count (pi-app-active-selector app) 60) => 18)
  (component-handle-input (pi-app-active-selector app) 'tab)
  (check (visible-count (pi-app-active-selector app) 60) => 6)
  (component-handle-input (pi-app-active-selector app) 'enter)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

;; Markdown 高亮：预览正文经 markdown 解析后上色（标题/代码/列表/表格）
(let* ((vt (make-virtual-terminal :width 80 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (md (string-join (list "# Title"
                          "Some **bold** text with `(liii tui)` inline code."
                          "1. ☐ **切换到 `main` 分支，拉取最新代码**"
                          "2. ☐ **基于最新 `main` 创建修复分支**"
                          "3. ☐ **补充真实计划内容的失败回归测试**"
                          "4. ☐ **修复 Markdown 有序列表及计划状态符号高亮**"
                          "5. ☐ **修复加粗文字及嵌套行内代码高亮**"
                          "6. ☐ **验证 Preview 和 Assistant 渲染兼容性**"
                          "7. ☐ **运行针对性测试并验收**"
                          "- item one" "| a | b |" "|---|---|" "| 1 | 2 |"
                        ) ;list
             "\n"
           ) ;string-join
       ) ;md
       (lines (string-split md "\n"))
      ) ;
  (handle-extension-ui! app 'preview "plan.md" lines)
  ;; 14 行超过半屏 body 6，plan.md 自动选全屏，足以容纳全部内容
  (let ((rendered (component-render (pi-app-active-selector app) 80)))
    ;; 标题行带 Heading1 上色（%fg-warning + 加粗+下划线）
    (check-true
      (any (lambda (l)
             (and (string-contains? l %fg-warning) (string-contains? l "# Title"))
           ) ;lambda
        rendered
      ) ;any
    ) ;check-true
    ;; 行内代码带上色（%fg-accent）
    (check-true (any (lambda (l) (string-contains? l %fg-accent)) rendered))
    ;; 有序列表和状态符号带列表高亮
    (check-true
      (any (lambda (l) (string-contains? l (string-append %fg-accent "1. ☐")))
        rendered
      ) ;any
    ) ;check-true
    ;; 加粗文字与嵌套行内代码分别保留样式
    (check-true
      (any
        (lambda (l)
          (and (string-contains? l %fg-warning)
            (string-contains? (strip-ansi l) "修复 Markdown")
          ) ;and
        ) ;lambda
        rendered
      ) ;any
    ) ;check-true
    (check-true
      (any (lambda (l) (string-contains? l (string-append %fg-accent "`main`")))
        rendered
      ) ;any
    ) ;check-true
    ;; 去 ANSI 后标题/列表/表格纯文本均在，表格表头在首窗口可见
    (let ((plain (string-join (map strip-ansi rendered) "\n")))
      (check-true (string-contains? plain "# Title"))
      (check-true (string-contains? plain "- item one"))
      (check-true
        (any (lambda (l) (and (string-contains? l "|") (string-contains? l "a")))
          (map strip-ansi rendered)
        ) ;any
      ) ;check-true
    ) ;let
  ) ;let
  (component-handle-input (pi-app-active-selector app) 'enter)
  (check (pi-app-active-selector app) => #f)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

;; 80×30 终端半屏：跳过边框和标题区，取 6 行正文，不把 UI 自身的颜色算作高亮。
;; 140 步超过半屏 body 6，plan.md 自动全屏；手动 Tab 切到半屏以匹配 6 行断言。

(define (preview-body comp)
  (take (drop (component-render comp 80) 4) 6)
) ;define

(let* ((vt (make-virtual-terminal :width 80 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
      ) ;
  (define (open-preview lines)
    (handle-extension-ui! app 'preview "plan.md" lines)
    (pi-app-active-selector app)
  ) ;define
  ;; 超过 128 行，逐页匹配原文，保留开头和连续空行，不重复块末占位行。
  (let* ((steps (map (lambda (n) (format #f "- step ~D with `code`" n)) (iota 140 1)))
         (lines (append '("" "# Long plan" "" "") steps))
         (comp (open-preview lines))
        ) ;
    ;; 144 行远超半屏 body 6，自动全屏；切到半屏后 body=6 与原文页面对齐
    (component-handle-input comp 'tab)
    (check-true (string-contains? (cadr (preview-body comp)) %fg-warning))
    (let loop
      ((rest lines))
      (let ((body (preview-body comp)) (next (drop rest 6)))
        (check (map strip-ansi body) => (take rest 6))
        (check-true (string-contains? (last body) (string-append %fg-accent "- ")))
        (check-true (string-contains? (last body) (string-append %fg-accent "`code`")))
        (when (pair? next)
          (component-handle-input comp 'page-down)
          (loop next)
        ) ;when
      ) ;let
    ) ;let
    (component-handle-input comp 'enter)
  ) ;let*
  (check (chan-try-recv! answers 'missing) => #t)

  ;; 超过 16KB 的长行前后仍有标题高亮。
  ;; 17KB 行在 80 列下折成约 213 视觉行；切到半屏（body=6）翻页到末页，末行为 ## End 且高亮。
  (let ((comp (open-preview (list "# Big" (make-string 17000 #\a) "## End"))))
    (let ((body (preview-body comp)))
      (check-true (string-contains? (car body) %fg-warning))
      (check (strip-ansi (car body)) => "# Big")
      (check (strip-ansi (cadr body)) => (make-string 80 #\a))
    ) ;let
    (component-handle-input comp 'tab)
    ;; 半屏 body=6，约 215 视觉行，max-off=209；翻页 36 次后定在末页
    (let loop
      ((n 36))
      (when (> n 0)
        (component-handle-input comp 'page-down)
        (loop (- n 1))
      ) ;when
    ) ;let
    (let ((body (preview-body comp)))
      (check-true (string-contains? (last body) %fg-warning))
      (check (strip-ansi (last body)) => "## End")
    ) ;let
    (component-handle-input comp 'enter)
  ) ;let
  (check (chan-try-recv! answers 'missing) => #t)
  ;; 调用方未按行拆分时，回退纯文本仍可读；plan.md 不可取消，Enter 继续。
  (let ((comp (open-preview '("# Fallback\n- still readable"))))
    ;; 1 行回退纯文本，auto 半屏
    (check (take (preview-body comp) 2) => '("# Fallback" "- still readable"))
    (component-handle-input comp 'escape)
    (check (chan-try-recv! answers 'missing) => 'missing)
    (component-handle-input comp 'enter)
  ) ;let
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

(check-report)
