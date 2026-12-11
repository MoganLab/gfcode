(define-library (gfcode app interactive completion-context)
  (export completion-context completion-needs-quotes?)
  (import (scheme base) (scheme char) (liii unicode) (liii string))
  (begin
    ;; Scan code points once; byte indices and terminal cell widths are not columns.
    (define (characters s)
      (let* ((b (string->utf8 s)) (n (bytevector-length b)))
        (let loop
          ((i 0) (chars '()))
          (if (= i n)
            (list->vector (reverse chars))
            (loop (bytevector-advance-utf8 b i n)
              (cons (integer->char (utf8->codepoint-at b i)) chars)
            ) ;loop
          ) ;if
        ) ;let
      ) ;let*
    ) ;define
    (define (separator? c)
      (or (char-whitespace? c)
        (memv c
          '(#\， #\． #\： #\； #\！ #\？ #\（ #\） #\［ #\］ #\｛
            #\｝ #\“ #\” #\‘ #\’ #\… #\— #\、 #\。 #\《 #\》
            #\〈 #\〉 #\「 #\」 #\『 #\』 #\【 #\】 #\・)
        ) ;memv
      ) ;or
    ) ;define
    (define (completion-needs-quotes? value)
      (let ((v (characters value)))
        (let loop
          ((i 0))
          (and (< i (vector-length v))
            (or (and (separator? (vector-ref v i)) #t) (loop (+ i 1)))
          ) ;and
        ) ;let
      ) ;let
    ) ;define
    (define wrappers '((#\( . #\))
                       (#\[ . #\])
                       (#\{ . #\})
                       (#\< . #\>)
                       (#\` . #\`)))
    (define (path-delimiter? c)
      (or (separator? c) (memv c '(#\" #\' #\=)))
    ) ;define
    (define (unclosed-quote v n)
      (let loop
        ((i 0) (open #f))
        (cond ((= i n) open)
              ((char=? (vector-ref v i) #\") (loop (+ i 1) (and (not open) i)))
              (else (loop (+ i 1) open))
        ) ;cond
      ) ;let
    ) ;define
    (define (boundary? v start delimiter?)
      (or (= start 0)
        (let ((prev (vector-ref v (- start 1))))
          (or (delimiter? prev)
            (and (assv prev wrappers) (boundary? v (- start 1) delimiter?))
          ) ;or
        ) ;let
      ) ;or
    ) ;define
    (define (token-start v n)
      (let loop
        ((i n))
        (if
          (or (= i 0) (path-delimiter? (vector-ref v (- i 1))))
          i
          (loop (- i 1))
        ) ;if
      ) ;let
    ) ;define
    (define (skip-wrappers v i n)
      (let ((pair (and (< i n) (assv (vector-ref v i) wrappers))))
        (if
          (and pair
            (not
              (let loop
                ((j (+ i 1)))
                (and (< j n) (or (char=? (cdr pair) (vector-ref v j)) (loop (+ j 1))))
              ) ;let
            ) ;not
          ) ;and
          (skip-wrappers v (+ i 1) n)
          i
        ) ;if
      ) ;let
    ) ;define
    (define (suffix text i n)
      (if (= i n) "" (utf8-substring text i n))
    ) ;define
    (define (path-context text v n)
      (let* ((q (unclosed-quote v n))
             (at-q
               (and q (> q 0) (char=? (vector-ref v (- q 1)) #\@))
             ) ;at-q
             (q-start (if at-q (- q 1) q))
             (quoted? (and q (boundary? v q-start (if at-q separator? path-delimiter?)) #t))
             (start (if quoted? q-start (skip-wrappers v (token-start v n) n)))
             (at? (and (< start n)
                    (char=? (vector-ref v start) #\@)
                    (boundary? v start separator?)
                  ) ;and
             ) ;at?
             (query (+ start (if quoted? 1 0) (if at? 1 0)))
            ) ;
        (list (if at? 'at-file 'path)
          (suffix text start n)
          (suffix text query n)
          quoted?
          start
        ) ;list
      ) ;let*
    ) ;define
    (define (completion-context lines row col reason)
      (let* ((text (if (zero? col) "" (utf8-substring (list-ref lines row) 0 col)))
             (trimmed (utf8-string-trim-left text))
             (slash? (string-starts? trimmed "/"))
             (space (string-index trimmed #\space))
             (command? (and slash? (not space) (= row 0)))
             (tab? (eq? reason 'tab))
             (ctx (path-context text (characters text) col))
            ) ;
        (cond ((and tab? command?) (command-context trimmed col))
              ((and tab? slash? (not (string-index (utf8-string-trim-right trimmed) #\space)))
               #f
              ) ;
              ((and (not tab?) (string-starts? trimmed "!")) #f)
              ((eq? (car ctx) 'at-file) ctx)
              ((and (not tab?) command?) (command-context trimmed col))
              ((and (not tab?) slash? (= row 0) space)
               (let ((arg (substring trimmed (+ space 1) (string-length trimmed))))
                 (list 'argument arg arg #f (- col (utf8-string-length arg)))
               ) ;let
              ) ;
              ((memq reason '(tab refresh)) ctx)
              (else #f)
        ) ;cond
      ) ;let*
    ) ;define
    (define (command-context trimmed col)
      (list 'command
        trimmed
        (suffix trimmed 1 (utf8-string-length trimmed))
        #f
        (- col (utf8-string-length trimmed))
      ) ;list
    ) ;define
  ) ;begin
) ;define-library
