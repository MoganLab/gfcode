(define-library (gfcode app interactive extension-ui)
  (export make-extension-ui handle-extension-ui!)
  (import (scheme base)
    (liii go)
    (liii list)
    (liii string)
    (liii tui)
    (liii tui component)
    (liii unicode)
    (only (liii highlight block-match) %blank-line?)
    (only (liii pi code utils shell) sanitize-display-text)
    (only (liii tui text-width) wrap-text)
    (gfcode app interactive views theme)
    (gfcode app interactive views markdown)
    (gfcode app interactive views ansi-lines)
    (gfcode app interactive state)
  ) ;import
  (begin
    (define preview-worker (%worker-markdown-parser))
    (define (preview-skipped-blank line row)
      (and
        (not (and row (string=? line (car row))))
        (let ((text (string-trim-right (sanitize-display-text line) #\return)))
          (cond
           ((and row (string=? text (car row))) #f)
           ((string-null? text) '(""))
           ((%blank-line? text) (list text (list 0 (string-length text) "Plain")))
           (else #f)
          ) ;cond
        ) ;let
      ) ;and
    ) ;define
    (define (preview-patch-rows lines patches)
      (let ((rows (make-vector (+ 1 (length lines)) #f)))
        (for-each
          (lambda (patch) (vector-copy! rows (caddr patch) (list->vector (cadr patch))))
          patches
        ) ;for-each
        (let loop
          ((ls lines) (i 0) (out '()))
          (if (null? ls)
            (reverse out)
            (let* ((row (vector-ref rows i)) (blank (preview-skipped-blank (car ls) row)))
              (if blank
                (loop (cdr ls) i (cons blank out))
                (loop (cdr ls) (+ i 1) (cons row out))
              ) ;if
            ) ;let*
          ) ;if
        ) ;let
      ) ;let
    ) ;define
    (define (parse-preview-markdown lines)
      (and (pair? lines)
        (catch #t
          (lambda ()
            (let* ((patches (preview-worker (string-join lines "\n" 'suffix) 0 #t))
                   (rows (and (pair? patches) (preview-patch-rows lines patches)))
                  ) ;
              (and (%markdown-rows? rows) rows)
            ) ;let*
          ) ;lambda
          (lambda args #f)
        ) ;catch
      ) ;and
    ) ;define
    (define (make-extension-ui events answers)
      (define (dispatch key wait?)
        (lambda args
          (and (chan-send! events (cons 'extension_ui (cons key args)) 2000)
            (if wait? (chan-recv! answers) #t)
          ) ;and
        ) ;lambda
      ) ;define
      (list (cons 'select (dispatch 'select #t))
        (cons 'editor (dispatch 'editor #t))
        (cons 'preview (dispatch 'preview #t))
        (cons 'status (dispatch 'status #f))
        (cons 'widget (dispatch 'widget #f))
      ) ;list
    ) ;define

    (define (choice-lines title options index width)
      (let* ((w (max 1 width))
             (border (string-append %fg-border (utf8-make-string w #\─) %ansi-reset))
             (start
               (max 0 (min (- index 5) (- (length options) 10)))
             ) ;start
             (visible (min 10 (length options)))
            ) ;
        (define (styled color text)
          (map (lambda (part) (string-append color part %ansi-reset)) (wrap-text text w))
        ) ;define
        (define (row option i)
          (if (= i index)
            (styled %fg-accent (string-append " → " option))
            (styled %fg-user (string-append "   " option))
          ) ;if
        ) ;define
        (append (list border "")
          (styled (string-append %fg-accent "\x1b;[1m") (string-append " " title))
          '("")
          (apply append
            (map row (take (drop options start) visible) (iota visible start))
          ) ;apply
          (if (> (length options) visible)
            (styled %fg-dim (format #f "  (~D/~D)" (+ index 1) (length options)))
            '()
          ) ;if
          '("")
          (styled %fg-output " ↑↓ navigate  Enter select  Esc cancel")
          (list "" border)
        ) ;append
      ) ;let*
    ) ;define

    (define (move-index key index size)
      (case key
       ((up) (max 0 (- index 1)))
       ((down) (max 0 (min (- size 1) (+ index 1))))
       (else index)
      ) ;case
    ) ;define

    (define (preview-target rows mode)
      (max 6 (if (eq? mode 'half) (quotient rows 2) (- rows 3)))
    ) ;define
    (define (preview-half-body rows)
      (max 1 (- (preview-target rows 'half) 9))
    ) ;define
    (define (preview-visual-line-count display-lines md? width)
      (if md?
        (length (%markdown-visual-lines display-lines width))
        (length
          (apply append (map (lambda (line) (wrap-text line width)) display-lines))
        ) ;length
      ) ;if
    ) ;define
    (define (preview-auto-resolve display-lines md? half-body width)
      (if (> (length display-lines) half-body)
        'full
        (if (<= (preview-visual-line-count display-lines md? width) half-body)
          'half
          'full
        ) ;if
      ) ;if
    ) ;define
    (define (preview-offset key index size step)
      (let ((k (cond ((char? key) (string key)) (else key))))
        (cond ((or (eq? k 'up) (equal? k "k")) (max 0 (- index 1)))
              ((or (eq? k 'down) (equal? k "j")) (min (- size 1) (+ index 1)))
              ((eq? k 'page-up) (max 0 (- index (max 1 step))))
              ((eq? k 'page-down) (min (- size 1) (+ index (max 1 step))))
              (else index)
        ) ;cond
      ) ;let
    ) ;define

    (define (preview-lines title lines offset width body-count md?)
      (let* ((w (max 1 width))
             (border (string-append %fg-border (utf8-make-string w #\─) %ansi-reset))
             (rows (max 1 body-count))
             (total (length lines))
             (last (max 0 (- total 1)))
             (start (max 0 (min offset last)))
             (available (max 0 (- total start)))
             (body (take (drop lines start) (min rows available)))
            ) ;
        (define (styled color text)
          (map (lambda (part) (string-append color part %ansi-reset)) (wrap-text text w))
        ) ;define
        (define body-visual
          (let ((raw
                  (if md?
                    (%markdown-visual-lines body w)
                    (apply append (map (lambda (line) (wrap-text line w)) body))
                  ) ;if
                ) ;raw
               ) ;
            (let loop
              ((acc raw) (n rows))
              (cond
               ((null? acc) (if (<= n 0) '() (cons "" (loop '() (- n 1)))))
               ((<= n 0) '())
               (else (cons (car acc) (loop (cdr acc) (- n 1))))
              ) ;cond
            ) ;let
          ) ;let
        ) ;define
        (define indicator
          (if (< (+ start (min rows available)) total)
            (car
              (styled %fg-dim
                (format #f
                  "  (~D-~D/~D lines)"
                  (+ start 1)
                  (+ start (min rows available))
                  total
                ) ;format
              ) ;styled
            ) ;car
            (car (styled %fg-dim (format #f "  (~D/~D lines)" total total)))
          ) ;if
        ) ;define
        (append (list border "")
          (styled (string-append %fg-accent "\x1b;[1m") (string-append " " title))
          '("")
          body-visual
          (list indicator)
          '("")
          (styled %fg-output
            " j/k or ↑↓ scroll  PgUp/PgDn page  Tab size  Enter continue  Esc back"
          ) ;styled
          (list "" border)
        ) ;append
      ) ;let*
    ) ;define

    (define (install-selector! app key title value answers)
      (let* ((select? (eq? key 'select))
             (preview? (eq? key 'preview))
             (md-rows (and preview? (parse-preview-markdown value)))
             (display-lines (or md-rows value))
             (md? (and md-rows #t))
             (index 0)
             (height-mode (if (and preview? (equal? title "plan.md")) 'auto 'half))
             (last-mode 'half)
             (auto-width #f)
             (auto-rows #f)
             (auto-resolved 'half)
             (last-body 10)
             (ed (and (not select?)
                   (not preview?)
                   (make-text-input value :multiline #t :focused #t)
                 ) ;and
             ) ;ed
            ) ;
        (define (finish result)
          (%pi-app-active-selector-set! app #f)
          (chan-send! answers result 1000)
          #t
        ) ;define
        (define (preview-current-mode width term-rows)
          (or (and auto-width
                auto-rows
                (= auto-width width)
                (= auto-rows term-rows)
                auto-resolved
              ) ;and
            (let ((resolved (preview-auto-resolve display-lines md? (preview-half-body term-rows) width)
                  ) ;resolved
                 ) ;
              (set! auto-width width)
              (set! auto-rows term-rows)
              (set! auto-resolved resolved)
              resolved
            ) ;let
          ) ;or
        ) ;define
        (define (preview-body-count width)
          (let* ((term-rows (cadr (terminal-size (pi-app-term app))))
                 (mode (if (eq? height-mode 'auto) (preview-current-mode width term-rows) height-mode)
                 ) ;mode
                ) ;
            (set! last-mode mode)
            (set! last-body (max 1 (- (preview-target term-rows mode) 9)))
            last-body
          ) ;let*
        ) ;define
        (define (render comp width)
          (cond (select? (choice-lines title value index width))
                (preview? (preview-lines title display-lines index width (preview-body-count width) md?)
                ) ;preview?
                (else (cons title (component-render ed width)))
          ) ;cond
        ) ;define
        (define (input comp k)
          (case k
           ((escape ctrl-c) (finish #f))
           ((enter)
            (finish
              (cond (select? (and (pair? value) (list-ref value index)))
                    (preview? #t)
                    (else (editor-text ed))
              ) ;cond
            ) ;finish
           ) ;
           ((tab)
            (when preview?
              (let* ((size (terminal-size (pi-app-term app)))
                     (current (if (eq? height-mode 'auto)
                                (preview-current-mode (car size) (cadr size))
                                height-mode
                              ) ;if
                     ) ;current
                    ) ;
                (set! height-mode (if (eq? current 'half) 'full 'half))
              ) ;let*
            ) ;when
            #t
           ) ;
           (else
             (cond
               (select? (set! index (move-index k index (length value))))
               (preview? (set! index (preview-offset k index (length display-lines) last-body))
               ) ;preview?
               (else (component-handle-input ed k))
             ) ;cond
             #t
           ) ;else
          ) ;case
        ) ;define
        (%pi-app-active-selector-set! app
          (make-component :render render :handle-input input)
        ) ;%pi-app-active-selector-set!
      ) ;let*
    ) ;define

    (define (handle-extension-ui! app key title value)
      (let* ((state (%pi-app-extension-ui app)) (answers (vector-ref state 0)))
        (cond
         ((memq key '(status widget))
          (let* ((id (cons key title))
                 (items
                   (remove (lambda (p) (equal? id (car p))) (vector-ref state 1))
                 ) ;items
                ) ;
            (vector-set! state 1 (if value (append items (list (cons id value))) items))
          ) ;let*
         ) ;
         ((pi-app-active-selector app) (chan-send! answers #f 1000))
         (else (install-selector! app key title value answers))
        ) ;cond
      ) ;let*
    ) ;define
  ) ;begin
) ;define-library
