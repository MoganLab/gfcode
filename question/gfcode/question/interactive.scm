;;
;; Goldfish Scheme port Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode question interactive)
  (export make-questionnaire-component)
  (import (scheme base)
    (liii list)
    (liii string)
    (liii tui)
    (only (liii tui text-width) wrap-text)
    (liii unicode)
    (liii pi code core extensions)
    (gfcode question model)
  ) ;import
  (begin
    (define %fg-accent "\x1b;[38;2;167;152;215m")
    (define %fg-added "\x1b;[38;2;104;183;141m")
    (define %fg-title "\x1b;[1m\x1b;[38;2;222;224;225m")
    (define %fg-warning "\x1b;[38;2;205;154;34m")
    (define %fg-output "\x1b;[38;2;157;165;169m")
    (define %ansi-reset "\x1b;[0m")

    (define-record-type <questionnaire-state>
      (make-questionnaire-state questions answers done tab index editor)
      questionnaire-state?
      (questions questionnaire-state-questions)
      (answers questionnaire-state-answers)
      (done questionnaire-state-done)
      (tab questionnaire-state-tab questionnaire-state-tab-set!)
      (index questionnaire-state-index questionnaire-state-index-set!)
      (editor questionnaire-state-editor questionnaire-state-editor-set!)
    ) ;define-record-type

    (define (paint color text)
      (string-append color text %ansi-reset)
    ) ;define

    (define (muted text)
      (paint %fg-output text)
    ) ;define

    (define (state-question-count state)
      (vector-length (questionnaire-state-questions state))
    ) ;define

    (define (state-submit-tab? state)
      (= (questionnaire-state-tab state) (state-question-count state))
    ) ;define

    (define (state-current-question state)
      (vector-ref (questionnaire-state-questions state)
        (questionnaire-state-tab state)
      ) ;vector-ref
    ) ;define

    (define (state-option-count state)
      (let ((question (state-current-question state)))
        (+ (vector-length (question-options question))
          (if (question-allow-other? question) 1 0)
        ) ;+
      ) ;let
    ) ;define

    (define (state-all-answered? state)
      (every (lambda (x) x) (vector->list (questionnaire-state-answers state)))
    ) ;define

    (define (state-editor-back? state)
      (or
        (> (vector-length (question-options (state-current-question state))) 0)
        (> (state-question-count state) 1)
      ) ;or
    ) ;define

    (define (state-move! state t)
      (let* ((n (state-question-count state)) (tab (min n (max 0 t))))
        (questionnaire-state-tab-set! state tab)
        (questionnaire-state-index-set! state
          (if (= tab n)
            0
            (let ((a (vector-ref (questionnaire-state-answers state) tab)))
              (cond ((integer? a) a)
                    ((string? a) (vector-length (question-options (state-current-question state))))
                    (else 0)
              ) ;cond
            ) ;let
          ) ;if
        ) ;questionnaire-state-index-set!
        (questionnaire-state-editor-set! state #f)
      ) ;let*
    ) ;define

    (define (state-save! state value)
      (vector-set! (questionnaire-state-answers state)
        (questionnaire-state-tab state)
        value
      ) ;vector-set!
      (if (= (state-question-count state) 1)
       ((questionnaire-state-done state) (questionnaire-state-answers state))
       (state-move! state (+ (questionnaire-state-tab state) 1))
      ) ;if
    ) ;define

    (define (state-enter! state)
      (cond
       ((state-submit-tab? state)
        (when (state-all-answered? state)
          ((questionnaire-state-done state) (questionnaire-state-answers state))
        ) ;when
       ) ;
       ((questionnaire-state-editor state)
        (let ((s (string-trim-both (editor-text (questionnaire-state-editor state)))))
          (unless (string-null? s)
            (state-save! state s)
          ) ;unless
        ) ;let
       ) ;
       ((< (questionnaire-state-index state)
          (vector-length (question-options (state-current-question state)))
        ) ;<
        (state-save! state (questionnaire-state-index state))
       ) ;
       (else (questionnaire-state-editor-set! state (make-text-input "" :focused #t)))
      ) ;cond
    ) ;define

    (define (state-handle-key! state key)
      (let ((editor (questionnaire-state-editor state))
            (tab (questionnaire-state-tab state))
            (n (state-question-count state))
           ) ;
        (cond ((and editor (eq? key 'escape) (state-editor-back? state))
               (questionnaire-state-editor-set! state #f)
              ) ;
              ((memq key '(escape ctrl-c)) ((questionnaire-state-done state) #f))
              ((eq? key 'enter) (state-enter! state))
              (editor (component-handle-input editor key))
              ((eq? key 'left) (state-move! state (- tab 1)))
              ((and (> n 1) (eq? key 'tab)) (state-move! state (modulo (+ tab 1) (+ n 1))))
              ((and (> n 1) (eq? key 'right)) (state-move! state (+ tab 1)))
              ((state-submit-tab? state) #t)
              ((eq? key 'up)
               (questionnaire-state-index-set! state
                 (max 0 (- (questionnaire-state-index state) 1))
               ) ;questionnaire-state-index-set!
              ) ;
              ((eq? key 'down)
               (questionnaire-state-index-set! state
                 (min (- (state-option-count state) 1) (+ (questionnaire-state-index state) 1))
               ) ;questionnaire-state-index-set!
              ) ;
        ) ;cond
      ) ;let
    ) ;define

    (define (option-row selected? s j)
      (let ((line (string-append (if (and selected? (zero? j)) "> " "  ") s)))
        (if selected? (paint %fg-accent line) line)
      ) ;let
    ) ;define

    (define (option-lines state i width)
      (let* ((question (state-current-question state))
             (opts (question-options question))
             (custom? (= i (vector-length opts)))
             (o (and (not custom?) (vector-ref opts i)))
             (label (if o
                      (question-option-label o)
                      (if (questionnaire-state-editor state)
                        "Type something… ✎"
                        "Type something…"
                      ) ;if
                    ) ;if
             ) ;label
             (desc (and o (or (question-option-description o) "")))
             (lines (wrap-text (format #f "~D. ~A" (+ i 1) label) (max 1 (- width 2))))
            ) ;
        (append
          (map
            (lambda (s j) (option-row (= i (questionnaire-state-index state)) s j))
            lines
            (iota (length lines))
          ) ;map
          (if (and desc (not (string-null? desc)))
            (map (lambda (s) (muted (string-append "     " s)))
              (wrap-text desc (max 1 (- width 5)))
            ) ;map
            '()
          ) ;if
        ) ;append
      ) ;let*
    ) ;define

    (define (tab-label state i)
      (let* ((submit? (= i (state-question-count state)))
             (done? (if submit?
                      (state-all-answered? state)
                      (vector-ref (questionnaire-state-answers state) i)
                    ) ;if
             ) ;done?
             (s
               (if submit?
                 "✓ Submit"
                 (string-append (if done? "■ " "□ ")
                   (question-label (vector-ref (questionnaire-state-questions state) i))
                 ) ;string-append
               ) ;if
             ) ;s
            ) ;
        (cond ((= i (questionnaire-state-tab state))
               (paint %fg-accent (string-append "[" s "]"))
              ) ;
              (done? (paint %fg-added s))
              (else (muted s))
        ) ;cond
      ) ;let*
    ) ;define

    (define (summary state i)
      (let* ((question (vector-ref (questionnaire-state-questions state) i))
             (a (vector-ref (questionnaire-state-answers state) i))
             (text
               (cond
                ((integer? a)
                 (question-option-label (vector-ref (question-options question) a))
                ) ;
                ((string? a) (string-append "(wrote) " a))
                (else (paint %fg-warning "Unanswered"))
               ) ;cond
             ) ;text
            ) ;
        (string-append " " (muted (string-append (question-label question) ": ")) text)
      ) ;let*
    ) ;define

    (define (question-lines state width)
      (let ((start (max 0 (- (questionnaire-state-index state) 9))))
        (append
          (list
            (paint %fg-title
              (string-append " " (question-prompt (state-current-question state)))
            ) ;paint
            ""
          ) ;list
          (apply append
            (map (lambda (i) (option-lines state i width))
              (iota (min 10 (- (state-option-count state) start)) start)
            ) ;map
          ) ;apply
          (if (questionnaire-state-editor state)
            (append (list "" (muted " Your answer:"))
              (component-render (questionnaire-state-editor state) width)
            ) ;append
            '()
          ) ;if
        ) ;append
      ) ;let
    ) ;define

    (define (state-render state width)
      (let* ((border (paint %fg-accent (utf8-make-string (max 1 width) #\─)))
             (body
               (if (state-submit-tab? state)
                 (cons (paint %fg-title " Ready to submit")
                   (map (lambda (i) (summary state i)) (iota (state-question-count state)))
                 ) ;cons
                 (question-lines state width)
               ) ;if
             ) ;body
             (hint
               (cond ((questionnaire-state-editor state)
                      (if (state-editor-back? state)
                        "Enter to save • Esc back • Ctrl+C cancel"
                        "Enter to save • Esc cancel"
                      ) ;if
                     ) ;
                     ((state-submit-tab? state) "Enter to submit")
                     (else "↑↓ select • Enter confirm • Esc cancel")
               ) ;cond
             ) ;hint
            ) ;
        (append (list border)
          (if (> (state-question-count state) 1)
            (append
              (wrap-text
                (string-append " ← "
                  (string-join
                    (map (lambda (i) (tab-label state i)) (iota (+ (state-question-count state) 1)))
                    "  "
                  ) ;string-join
                  " →"
                ) ;string-append
                width
              ) ;wrap-text
              '("")
            ) ;append
            '()
          ) ;if
          (apply append (map (lambda (s) (wrap-text s width)) body))
          (list "")
          (wrap-text
            (muted
              (string-append " "
                (if (and (> (state-question-count state) 1)
                      (not (questionnaire-state-editor state))
                    ) ;and
                  "Tab/←→ navigate • "
                  ""
                ) ;if
              ) ;string-append
            ) ;muted
            width
          ) ;wrap-text
          (list border)
        ) ;append
      ) ;let*
    ) ;define

    (define (state-cursor-position state width)
      (let ((marker "\x1b;[7m"))
        (let loop
          ((ls (state-render state width)) (row 0))
          (if (null? ls)
            '(0 0)
            (let ((line (car ls)))
              (let ((i (string-index line (lambda (c) (char=? c #\x1b)))))
                (if (and i (string-contains? line marker))
                  (list row (display-width (strip-ansi (string-take line i))))
                  (loop (cdr ls) (+ row 1))
                ) ;if
              ) ;let
            ) ;let
          ) ;if
        ) ;let
      ) ;let
    ) ;define

    (define (make-questionnaire-component qs done)
      (let* ((n (vector-length qs))
             (questions
               (let ((out (make-vector n)))
                 (let loop
                   ((i 0))
                   (when (< i n)
                     (let ((q (vector-ref qs i)))
                       (vector-set! out i (if (question? q) q (question-from-json q i)))
                     ) ;let
                     (loop (+ i 1))
                   ) ;when
                 ) ;let
                 out
               ) ;let
             ) ;questions
             (state (make-questionnaire-state questions (make-vector n #f) done 0 0 #f))
            ) ;
        (state-move! state 0)
        (make-extension-component
          :render          (lambda (width) (state-render state width))
          :handle-input    (lambda (key) (state-handle-key! state key) #t)
          :cursor-position (lambda (width) (state-cursor-position state width))
        ) ;make-extension-component
      ) ;let*
    ) ;define
  ) ;begin
) ;define-library
