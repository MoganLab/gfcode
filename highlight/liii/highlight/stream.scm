;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the Apache License, Version 2.0 (the "License");
;; you may not use this file except in compliance with the License.
;; You may obtain a copy of the License at
;;
;; http://www.apache.org/licenses/LICENSE-2.0
;;
;; Unless required by applicable law or agreed to in writing, software
;; distributed under the License is distributed on an "AS IS" BASIS,
;; WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
;; See the License for the specific language governing permissions and
;; limitations under the License.
;;

(define-library (liii highlight stream)
  (import (scheme base)
    (liii base)
    (liii string)
    (liii highlight rule)
    (liii highlight definition)
    (liii highlight structure)
    (liii highlight highlighter)
  ) ;import
  (export make-structure-stream structure-stream? structure-stream-feed!
    structure-stream-finish! structure-stream-text
  ) ;export
  (begin

    (define*-record-type <structure-stream>
      (make-structure-stream def
        emit-event
        (state (initial-highlight-state def))
        (pending "")
        (open-stack '())
        (line-open '())
        (last-content #f)
        (content-box (list ""))
        (finished? #f)
        (line-sink #f)
      ) ;make-structure-stream
      structure-stream?
      (def structure-stream-def)
      (emit-event structure-stream-emit)
      (state structure-stream-state set-structure-stream-state!)
      (pending structure-stream-pending set-structure-stream-pending!)
      (open-stack structure-stream-open-stack set-structure-stream-open-stack!)
      (line-open structure-stream-line-open set-structure-stream-line-open!)
      (last-content structure-stream-last-content set-structure-stream-last-content!)
      (content-box structure-stream-content-box)
      (line-sink stream-line-sink)
      (finished? structure-stream-finished? set-structure-stream-finished?!)
    ) ;define*-record-type

    (define (%emit stream event)
     ((structure-stream-emit stream) event)
    ) ;define

    (define (%record-text stream text)
      (set-car! (structure-stream-content-box stream)
        (string-append (car (structure-stream-content-box stream)) text)
      ) ;set-car!
    ) ;define

    (define (structure-stream-text stream)
      (car (structure-stream-content-box stream))
    ) ;define

    (define (%find-structure-by-event structure-set event-name begin?)
      (let loop
        ((defs (structure-set-structures structure-set)))
        (cond ((null? defs) #f)
              ((string=?
                 (if begin?
                   (structure-definition-begin (car defs))
                   (or (structure-definition-end (car defs)) "")
                 ) ;if
                 event-name
               ) ;string=?
               (car defs)
              ) ;
              (else (loop (cdr defs)))
        ) ;cond
      ) ;let
    ) ;define

    (define (%merge-metadata static dynamic)
      (let loop
        ((rest static) (acc dynamic))
        (cond ((null? rest) acc)
              ((assq (caar rest) acc) (loop (cdr rest) acc))
              (else (loop (cdr rest) (cons (car rest) acc)))
        ) ;cond
      ) ;let
    ) ;define

    (define (%open-structure stream sdef piece meta)
      (set-structure-stream-last-content! stream #f)
      (%emit stream
        (list 'open
          (structure-definition-name sdef)
          (structure-definition-role sdef)
          (%merge-metadata (structure-definition-metadata sdef) meta)
        ) ;list
      ) ;%emit
      (set-structure-stream-open-stack! stream
        (cons (list sdef piece) (structure-stream-open-stack stream))
      ) ;set-structure-stream-open-stack!
      (if (eq? (structure-definition-scope sdef) 'line)
        (set-structure-stream-line-open! stream
          (cons (structure-definition-name sdef) (structure-stream-line-open stream))
        ) ;set-structure-stream-line-open!
      ) ;if
    ) ;define

    (define (%close-top stream closed? extra-text)
      (set-structure-stream-last-content! stream #f)
      (let* ((frame (car (structure-stream-open-stack stream)))
             (sdef (car frame))
             (text (string-append (cadr frame) extra-text))
            ) ;
        (set-structure-stream-open-stack! stream
          (cdr (structure-stream-open-stack stream))
        ) ;set-structure-stream-open-stack!
        (if (not (null? (structure-stream-open-stack stream)))
          (let ((parent (car (structure-stream-open-stack stream))))
            (set-structure-stream-open-stack! stream
              (cons (list (car parent) (string-append (cadr parent) text))
                (cdr (structure-stream-open-stack stream))
              ) ;cons
            ) ;set-structure-stream-open-stack!
          ) ;let
          (%record-text stream text)
        ) ;if
        (%emit stream
          (list 'close
            (structure-definition-name sdef)
            (structure-definition-role sdef)
            closed?
            text
          ) ;list
        ) ;%emit
        text
      ) ;let*
    ) ;define

    (define (%handle-close-event stream event-name piece)
      (let ((stack (structure-stream-open-stack stream)))
        (cond ((null? stack)
               (set-structure-stream-last-content! stream #f)
               (%emit stream (list 'error 'unexpected-close event-name))
               (%emit-content stream piece '() 0)
              ) ;
              ((string=? (or (structure-definition-end (caar stack)) "") event-name)
               (%close-top stream #t piece)
              ) ;
              (else (set-structure-stream-last-content! stream #f)
                (%emit stream
                  (list 'error
                    'mismatched-delimiter
                    (list event-name (structure-definition-name (caar stack)))
                  ) ;list
                ) ;%emit
                (%emit-content stream piece '() 0)
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define (%apply-event stream event-name piece meta)
      (let* ((sset (definition-structures (structure-stream-def stream)))
             (begin-def (%find-structure-by-event sset event-name #t))
            ) ;
        (cond (begin-def (%open-structure stream begin-def piece meta))
              ((%find-structure-by-event sset event-name #f)
               (%handle-close-event stream event-name piece)
              ) ;
              (else (%emit-content stream piece '() 0))
        ) ;cond
      ) ;let*
    ) ;define

    (define (%process-line stream line)
      (let*-values (((spans next-state events)
                     (highlight-line-events line
                       (structure-stream-state stream)
                       (structure-stream-def stream)
                     ) ;highlight-line-events
                    ) ;
                   ) ;
        (set-structure-stream-state! stream next-state)
        (let loop
          ((evs events) (pos 0))
          (if (null? evs)
            (%emit-content stream (substring line pos (string-length line)) spans pos)
            (let* ((ev (car evs))
                   (start (cadr ev))
                   (end (caddr ev))
                   (piece (substring line start end))
                  ) ;
              (%emit-content stream (substring line pos start) spans pos)
              (%apply-event stream (car ev) piece (cadddr ev))
              (loop (cdr evs) end)
            ) ;let*
          ) ;if
        ) ;let
      ) ;let*-values
    ) ;define

    (define (%emit-content stream text spans offset)
      (if (> (string-length text) 0)
        (let ((stack (structure-stream-open-stack stream)))
          (if (null? stack)
            (%emit-top-content stream text (%slice-spans spans offset text))
            (set-structure-stream-open-stack! stream
              (cons (list (caar stack) (string-append (cadar stack) text)) (cdr stack))
            ) ;set-structure-stream-open-stack!
          ) ;if
        ) ;let
      ) ;if
    ) ;define

    (define (%emit-top-content stream text spans)
      (let ((prev (structure-stream-last-content stream)))
        (if prev
          (begin
            (set-car! (cdr prev) (string-append (cadr prev) text))
            (set-car! (cddr prev) (append (caddr prev) spans))
            (%record-text stream text)
          ) ;begin
          (let ((ev (list 'content text spans)))
            (set-structure-stream-last-content! stream ev)
            (%record-text stream text)
            (%emit stream ev)
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define (%slice-spans spans offset text)
      (let ((end (+ offset (string-length text))))
        (let loop
          ((rest spans) (acc '()))
          (if (null? rest)
            (reverse acc)
            (let* ((sp (car rest)) (s (car sp)) (e (+ s (cadr sp))))
              (if (and (>= s offset) (<= e end))
                (loop (cdr rest) (cons (cons (- s offset) (cdr sp)) acc))
                (loop (cdr rest) acc)
              ) ;if
            ) ;let*
          ) ;if
        ) ;let
      ) ;let
    ) ;define

    (define (%finish-line stream newline)
      (let loop
        ((names (structure-stream-line-open stream)))
        (if (not (null? names)) (begin (%close-top stream #t "") (loop (cdr names))))
      ) ;let
      (set-structure-stream-line-open! stream '())
      (%emit-content stream newline '() 0)
    ) ;define

    (define (structure-stream-feed! stream chunk)
      (if (structure-stream-finished? stream)
        (error 'structure-stream-error "Cannot feed a finished stream")
      ) ;if
      (%feed-chunk stream chunk)
    ) ;define

    (define (%deliver-line stream line newline)
      (let ((sink (stream-line-sink stream)))
        (if sink
          (let-values (((spans next events)
                        (highlight-line-events line
                          (structure-stream-state stream)
                          (structure-stream-def stream)
                        ) ;highlight-line-events
                       ) ;
                      ) ;
            (set-structure-stream-state! stream next)
            (sink line newline spans events)
          ) ;let-values
          (begin
            (%process-line stream line)
            (%finish-line stream newline)
          ) ;begin
        ) ;if
      ) ;let
    ) ;define

    (define (%feed-line-at stream text start i)
      (let ((end
              (if
                (and (> i start) (char=? (string-ref text (- i 1)) #\return))
                (- i 1)
                i
              ) ;if
            ) ;end
           ) ;
        (%deliver-line stream (substring text start end) (substring text end (+ i 1)))
      ) ;let
    ) ;define

    (define (%feed-chunk stream chunk)
      (let ((text (string-append (structure-stream-pending stream) chunk)))
        (set-structure-stream-pending! stream "")
        (let ((len (string-length text)))
          (let loop
            ((i 0) (start 0))
            (cond ((= i len) (%keep-or-process-tail stream (substring text start len)))
                  ((char=? (string-ref text i) #\newline)
                   (%feed-line-at stream text start i)
                   (loop (+ i 1) (+ i 1))
                  ) ;
                  (else (loop (+ i 1) start))
            ) ;cond
          ) ;let
        ) ;let
      ) ;let
    ) ;define

    (define (%keep-or-process-tail stream tail)
      (if (> (string-length tail) 0) (set-structure-stream-pending! stream tail) #f)
    ) ;define

    (define (structure-stream-finish! stream)
      (if (not (structure-stream-finished? stream))
        (begin
          (set-structure-stream-finished?! stream #t)
          (%finish-stream stream)
        ) ;begin
      ) ;if
    ) ;define

    (define (%finish-stream stream)
      (let ((pending (structure-stream-pending stream)))
        (set-structure-stream-pending! stream "")
        (when (> (string-length pending) 0)
          (if (stream-line-sink stream)
            (%deliver-line stream pending "")
            (%process-line stream pending)
          ) ;if
        ) ;when
      ) ;let
      (let loop
        ((names (structure-stream-line-open stream)))
        (if (not (null? names)) (begin (%close-top stream #t "") (loop (cdr names))))
      ) ;let
      (set-structure-stream-line-open! stream '())
      (let loop
        ()
        (if (not (null? (structure-stream-open-stack stream)))
          (let ((sdef (caar (structure-stream-open-stack stream))))
            (if (eq? (structure-definition-on-eof sdef) 'error-and-emit)
              (%emit stream (list 'error 'unexpected-eof (structure-definition-name sdef)))
            ) ;if
            (%close-top stream #f "")
            (loop)
          ) ;let
        ) ;if
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
