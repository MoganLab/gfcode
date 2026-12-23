;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; Widget 行渲染辅助：按宽度拆分、限高与截断。
;; 对齐上游每个字符串 Widget 最多 10 行正文，超出追加截断提示；
;; 渲染层再按终端剩余高度进一步收缩。
(define-library (gfcode app interactive widget-render)
  (export widget-visible-lines widgets-visible-lines %pi-widget-max-lines
    flat-line-list %pi-scroll-hint-line fit-status-lines
  ) ;export
  (import (scheme base)
    (liii list)
    (only (liii string) string-contains? string-split string-ends? string-position)
    (only (liii tui text-width) display-width truncate-to-width strip-ansi)
    (gfcode app interactive views theme)
  ) ;import
  (begin

    (define %pi-widget-max-lines 10)
    (define %pi-widget-trunc-hint "... (widget truncated)")

    ;; 把一个 Widget 的原始行列表按宽度拆分内嵌换行并截断到显示宽度，
    ;; 再按 %pi-widget-max-lines 限高，超出追加截断提示。返回最终行列表。
    (define (widget-visible-lines lines w)
      (let* ((split
               (append-map (lambda (item)
                             (if (string-contains? item "\n") (string-split item "\n") (list item))
                           ) ;lambda
                 lines
               ) ;append-map
             ) ;split
             (safe (map (lambda (line) (truncate-to-width line w)) split))
            ) ;
        (if (<= (length safe) %pi-widget-max-lines)
          safe
          (append (take safe %pi-widget-max-lines)
            (list (string-append %fg-dim (truncate-to-width %pi-widget-trunc-hint w) %ansi-reset)
            ) ;list
          ) ;append
        ) ;if
      ) ;let*
    ) ;define

    ;; 多个 Widget 的全部可见行列表，按顺序拼接，每个 Widget 独立限高。
    (define (widgets-visible-lines widget-line-lists w)
      (append-map (lambda (lines) (widget-visible-lines lines w)) widget-line-lists)
    ) ;define

    ;; 把“单个字符串或字符串列表”展平为一维行列表：字符串算一行，列表原样保留。
    (define (flat-line-list items)
      (append-map (lambda (p) (if (list? p) p (list p))) items)
    ) ;define

    (define %plan-quit-hint " · /plan --quit: exit plan mode")
    (define %review-hint-auto " · /review: switch to manual")
    (define %review-hint-manual " · /review --auto: switch to auto")

    ;; 规划态状态栏窄屏裁剪：完整文案放不下时隐藏末尾退出提示，保留模式
    ;; 名称与切换提示，末尾复位符补回，避免串染后续行；其他状态行原样返回。
    (define (fit-plan-mode-status line w)
      (cond
       ((or (<= w 0) (<= (display-width line) w)) line)
       ((not (string-ends? line %ansi-reset)) line)
       (else
         (let* ((body (substring line 0 (- (string-length line) (string-length %ansi-reset))))
                (pos (string-position %plan-quit-hint body))
               ) ;
           (if pos (string-append (substring body 0 pos) %ansi-reset) line)
         ) ;let*
       ) ;else
      ) ;cond
    ) ;define

    ;; Review 状态栏窄屏裁剪：完整文案放不下时优先隐藏末尾反向切换提示，
    ;; 保留模式名称与轮次；末尾复位符补回。仅识别带 %ansi-reset 尾的行。
    (define (fit-review-mode-status line w)
      (cond
       ((or (<= w 0) (<= (display-width line) w)) line)
       ((not (string-ends? line %ansi-reset)) line)
       (else
         (let* ((body (substring line 0 (- (string-length line) (string-length %ansi-reset)))))
           (cond
            ((string-position %review-hint-auto body)
             =>
             (lambda (pos) (string-append (substring body 0 pos) %ansi-reset))
            ) ;
            ((string-position %review-hint-manual body)
             =>
             (lambda (pos) (string-append (substring body 0 pos) %ansi-reset))
            ) ;
            (else line)
           ) ;cond
         ) ;let*
       ) ;else
      ) ;cond
    ) ;define

    (define (fit-status-lines lines w)
      (map (lambda (line) (fit-review-mode-status (fit-plan-mode-status line w) w))
        lines
      ) ;map
    ) ;define

    ;; 未跟随末尾时，在视口底部叠加“跳到最新消息”提示行
    ;; （对齐上游 tui-alt-screen.ts 的 scrollToEndIndicator）
    (define (%pi-scroll-hint-line width)
      (let* ((label " ↓ Jump to latest message · Ctrl+End ")
             (label-w (display-width label))
            ) ;
        (if (<= width label-w)
          (let* ((cut (truncate-to-width label (max 0 width) ""))
                 (cut-w (display-width cut))
                 (pad (make-string (max 0 (- width cut-w)) #\space))
                ) ;
            (string-append %bg-pending %fg-title cut %ansi-reset pad)
          ) ;let*
          (let* ((left-pad (max 0 (quotient (- width label-w) 2)))
                 (right-pad (max 0 (- width (+ left-pad label-w))))
                ) ;
            (string-append (make-string left-pad #\space)
              %bg-pending
              %fg-title
              label
              %ansi-reset
              (make-string right-pad #\space)
            ) ;string-append
          ) ;let*
        ) ;if
      ) ;let*
    ) ;define

  ) ;begin
) ;define-library
