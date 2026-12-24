;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode app interactive renderers)
  (export format-tool-call format-tool-call-segments format-tool-result-lines
    extract-result-text format-bash-tool-result-lines format-tool-duration
    get-tool-arg %clean-tool-display-text
  ) ;export
  (import (scheme base)
    (liii string)
    (liii json)
    (liii list)
    (liii tui text-width)
    (liii pi code utils shell)
    (liii pi code core extensions)
    (gfcode app interactive renderers-helpers)
  ) ;import
  (begin

    (define (format-kv-pair pair)
      (if (pair? pair)
        (let ((k-str
                (cond ((symbol? (car pair)) (symbol->string (car pair)))
                      ((string? (car pair)) (car pair))
                      (else (object->string (car pair)))
                ) ;cond
              ) ;k-str
              (v-str
                (cond ((symbol? (cdr pair)) (symbol->string (cdr pair)))
                      ((string? (cdr pair)) (cdr pair))
                      (else (object->string (cdr pair)))
                ) ;cond
              ) ;v-str
             ) ;
          (string-append k-str "=" v-str)
        ) ;let
        (object->string pair)
      ) ;if
    ) ;define

    (define (format-generic-args args)
      (cond ((string? args) args)
            ((list? args) (string-join (map format-kv-pair args) " "))
            (else (object->string args))
      ) ;cond
    ) ;define

    (define (format-bash-call-segments args)
      (let* ((cmd (cond ((string? args) args)
                        ((list? args) (get-tool-arg "command" args))
                        (else #f)
                  ) ;cond
             ) ;cmd
             (timeout (if (list? args) (get-tool-arg "timeout" args #f) #f))
             (cmd-str
               (if
                 (and cmd (not (string-null? (string-trim-both cmd))))
                 cmd
                 "..."
               ) ;if
             ) ;cmd-str
             (timeout-suffix (if (number? timeout)
                               (string-append " (timeout " (number->string timeout) "s)")
                               ""
                             ) ;if
             ) ;timeout-suffix
            ) ;
        (if (string-null? timeout-suffix)
          (list (cons 'bold (string-append "$ " cmd-str)))
          (list (cons 'bold (string-append "$ " cmd-str)) (cons 'muted timeout-suffix))
        ) ;if
      ) ;let*
    ) ;define

    (define (read-range-suffix offset limit)
      (cond
       ((and (number? offset) (number? limit))
        (string-append ":"
          (number->string offset)
          "-"
          (number->string (+ offset limit -1))
        ) ;string-append
       ) ;
       ((number? offset) (string-append ":" (number->string offset)))
       (else "")
      ) ;cond
    ) ;define

    (define (format-read-call-segments args)
      (let* ((path
               (cond ((string? args) args)
                     ((list? args)
                      (or (get-tool-arg "path" args #f) (get-tool-arg "file_path" args #f) ".")
                     ) ;
                     (else ".")
               ) ;cond
             ) ;path
             (offset (if (list? args) (get-tool-arg "offset" args #f) #f))
             (limit (if (list? args) (get-tool-arg "limit" args #f) #f))
             (range (read-range-suffix offset limit))
            ) ;
        (if (string-null? range)
          (list (cons 'bold "read") (cons 'accent (string-append " " path)))
          (list (cons 'bold "read")
            (cons 'accent (string-append " " path))
            (cons 'warning range)
          ) ;list
        ) ;if
      ) ;let*
    ) ;define

    (define (format-file-call-segments tool-name args)
      (let ((path
              (cond ((string? args) args)
                    ((list? args)
                     (or (get-tool-arg "path" args #f) (get-tool-arg "file_path" args #f) ".")
                    ) ;
                    (else ".")
              ) ;cond
            ) ;path
           ) ;
        (list (cons 'bold tool-name) (cons 'accent (string-append " " path)))
      ) ;let
    ) ;define

    (define (format-pattern-call-segments tool-name args)
      (let* ((pattern (if (list? args) (get-tool-arg "pattern" args "") ""))
             (path (if (list? args) (get-tool-arg "path" args #f) #f))
            ) ;
        (list (cons 'bold tool-name)
          (cons 'accent
            (string-append " "
              (if (string=? tool-name "grep") (string-append "/" pattern "/") pattern)
            ) ;string-append
          ) ;cons
          (cons 'muted (string-append " in " (if path path ".")))
        ) ;list
      ) ;let*
    ) ;define

    (define (format-ls-call-segments args)
      (let ((path
              (cond ((string? args) args)
                    ((list? args) (or (get-tool-arg "path" args #f) "."))
                    (else ".")
              ) ;cond
            ) ;path
           ) ;
        (list (cons 'bold "ls") (cons 'accent (string-append " " path)))
      ) ;let
    ) ;define

    (define (format-web-search-call-segments args)
      (let ((query (if (list? args) (get-tool-arg "query" args "") "")))
        (list (cons 'bold "web_search") (cons 'accent (string-append " \"" query "\"")))
      ) ;let
    ) ;define

    (define (format-generic-call-segments name args)
      (let ((summary (format-generic-args args)))
        (if (string-null? (string-trim-both summary))
          (list (cons 'bold name))
          (list (cons 'bold name) (cons 'muted (string-append " " summary)))
        ) ;if
      ) ;let
    ) ;define

    (define (%lookup-extension-tool-def name)
      (let ((reg (or (current-extension-registry) (default-extension-registry))))
        (and reg (find-extension-tool reg name))
      ) ;let
    ) ;define

    (define (format-tool-call-segments name args)
      (cond ((string=? name "bash") (format-bash-call-segments args))
            ((string=? name "read") (format-read-call-segments args))
            ((string=? name "write") (format-file-call-segments "write" args))
            ((string=? name "edit") (format-file-call-segments "edit" args))
            ((string=? name "grep") (format-pattern-call-segments "grep" args))
            ((string=? name "find") (format-pattern-call-segments "find" args))
            ((string=? name "ls") (format-ls-call-segments args))
            ((string=? name "web_search") (format-web-search-call-segments args))
            (else
              (let* ((def (%lookup-extension-tool-def name))
                     (segs
                       (if (and def (procedure? (extension-tool-def-render-call def)))
                        ((extension-tool-def-render-call def) args #f #f)
                        #f
                       ) ;if
                     ) ;segs
                    ) ;
                (if segs segs (format-generic-call-segments name args))
              ) ;let*
            ) ;else
      ) ;cond
    ) ;define

    (define (format-tool-call name args)
      (apply string-append
        (map (lambda (seg) (cdr seg)) (format-tool-call-segments name args))
      ) ;apply
    ) ;define

    (define (format-tool-duration ms)
      (let ((seconds (/ ms 1000.0)))
        (if (< seconds 60)
          (let* ((tenths (inexact->exact (round (* seconds 10))))
                 (whole (quotient tenths 10))
                 (digit (remainder tenths 10))
                ) ;
            (string-append (number->string whole) "." (number->string digit) "s")
          ) ;let*
          (let* ((total-seconds (inexact->exact (floor seconds)))
                 (minutes (quotient total-seconds 60))
                 (remainder-seconds (remainder total-seconds 60))
                ) ;
            (if (< minutes 60)
              (string-append (number->string minutes)
                "m "
                (number->string remainder-seconds)
                "s"
              ) ;string-append
              (string-append (number->string (quotient minutes 60))
                "h "
                (number->string (remainder minutes 60))
                "m "
                (number->string remainder-seconds)
                "s"
              ) ;string-append
            ) ;if
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    (define %bash-preview-lines 5)

    (define (%collapsed-preview-lines clean width)
      (let* ((logical (string-split clean "\n"))
             (total (length logical))
             (tail (if (<= total %bash-preview-lines)
                     logical
                     (list-tail logical (- total %bash-preview-lines))
                   ) ;if
             ) ;tail
             (tail-visual (wrap-text (string-join tail "\n") width))
             (visual-total (length tail-visual))
             (shown (if (> visual-total %bash-preview-lines)
                      (list-tail tail-visual (- visual-total %bash-preview-lines))
                      tail-visual
                    ) ;if
             ) ;shown
             (shown-logical (if (> visual-total %bash-preview-lines) %bash-preview-lines (length tail))
             ) ;shown-logical
             (hidden (- total shown-logical))
            ) ;
        (if (> hidden 0)
          (cons (string-append "... ("
                  (number->string hidden)
                  " earlier lines, ctrl+o to expand)"
                ) ;string-append
            shown
          ) ;cons
          shown
        ) ;if
      ) ;let*
    ) ;define

    (define (%clean-tool-display-text raw)
      (string-replace (string-replace (sanitize-binary-output (strip-ansi raw)) "\r" "")
        "\t"
        "   "
      ) ;string-replace
    ) ;define

    (define (format-bash-tool-result-lines result width expanded?)
      (let* ((raw (string-trim-both (extract-result-text result)))
             (clean (%clean-tool-display-text raw))
             (w (max 1 width))
            ) ;
        (cond ((string-null? clean) '())
              (expanded? (wrap-text clean w))
              (else (%collapsed-preview-lines clean w))
        ) ;cond
      ) ;let*
    ) ;define

    (define (truncate-lines name raw-lines max-lines)
      (let* ((total (length raw-lines)) (skipped (- total max-lines)))
        (if (string=? name "bash")
          (cons (string-append "... ("
                  (number->string skipped)
                  " earlier lines, ctrl+o to expand)"
                ) ;string-append
            (drop raw-lines skipped)
          ) ;cons
          (append (take raw-lines max-lines)
            (list (string-append "... ("
                    (number->string skipped)
                    " more lines, ctrl+o to expand)"
                  ) ;string-append
            ) ;list
          ) ;append
        ) ;if
      ) ;let*
    ) ;define

    (define* (format-tool-result-lines name result (max-lines 5) (expanded? #f))
      (let* ((def (%lookup-extension-tool-def name))
             (custom-lines
               (if (and def (procedure? (extension-tool-def-render-result def)))
                ((extension-tool-def-render-result def) result #f #f #f)
                #f
               ) ;if
             ) ;custom-lines
            ) ;
        (cond (custom-lines custom-lines)
              ((or (not result) (and (string? result) (string-null? result))) '())
              (else
                (let* ((res-str (%clean-tool-display-text (extract-result-text result)))
                       (res-trimmed (string-trim-right res-str #\newline))
                      ) ;
                  (cond ((string-null? res-trimmed) '())
                        (expanded? (string-split res-trimmed "\n"))
                        ((= max-lines 0) '())
                        (else
                          (let ((raw-lines (string-split res-trimmed "\n")))
                            (if (<= (length raw-lines) max-lines)
                              raw-lines
                              (truncate-lines name raw-lines max-lines)
                            ) ;if
                          ) ;let
                        ) ;else
                  ) ;cond
                ) ;let*
              ) ;else
        ) ;cond
      ) ;let*
    ) ;define*
  ) ;begin

) ;define-library
