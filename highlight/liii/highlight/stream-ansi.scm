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

(define-library (liii highlight stream-ansi)
  (import (scheme base)
    (scheme char)
    (liii base)
    (liii string)
    (liii json)
    (liii highlight structure)
    (liii highlight definition)
    (liii highlight theme)
    (liii highlight highlighter)
    (liii highlight tui-render)
    (liii highlight stream)
    (liii highlight block-render)
  ) ;import
  (export make-ansi-structure-emitter ansi-structure-emitter?
    ansi-structure-emitter-feed! highlight-port-to-ansi-streaming
    highlight-port-to-ansi-mode
  ) ;export
  (begin

    (define*-record-type <ansi-structure-emitter>
      (make-ansi-structure-emitter def th emit-text (rendered 0) (render-state #f))
      ansi-structure-emitter?
      (def ansi-emitter-def)
      (th ansi-emitter-th)
      (emit-text ansi-emitter-emit-text)
      (rendered ansi-emitter-rendered set-ansi-emitter-rendered!)
      (render-state ansi-emitter-render-state set-ansi-emitter-render-state!)
    ) ;define*-record-type

    (define (%render-piece emitter piece)
      (let* ((def (ansi-emitter-def emitter))
             (state (or (ansi-emitter-render-state emitter) (initial-highlight-state def)))
            ) ;
        (let-values (((rendered next-state)
                      (highlight-text-to-ansi-state piece state def (ansi-emitter-th emitter))
                     ) ;
                    ) ;
          (set-ansi-emitter-render-state! emitter next-state)
          rendered
        ) ;let-values
      ) ;let*
    ) ;define

    (define (ansi-structure-emitter-feed! emitter stream event . opts)
      (let* ((final? (and (not (null? opts)) (car opts)))
             (text (structure-stream-text stream))
             (from (ansi-emitter-rendered emitter))
             (to (string-length text))
             (end
               (if final?
                 to
                 (let loop
                   ((i to))
                   (cond ((<= i from) from)
                         ((char=? (string-ref text (- i 1)) #\newline) i)
                         (else (loop (- i 1)))
                   ) ;cond
                 ) ;let
               ) ;if
             ) ;end
            ) ;
        (if (> end from)
          (let* ((piece (substring text from end))
                 (trailing-nl?
                   (and (> (string-length piece) 0)
                     (char=? (string-ref piece (- (string-length piece) 1)) #\newline)
                   ) ;and
                 ) ;trailing-nl?
                 (body
                   (if trailing-nl? (substring piece 0 (- (string-length piece) 1)) piece)
                 ) ;body
                 (rendered (%render-piece emitter body))
                 (out-text (if trailing-nl? (string-append rendered "\n") rendered))
                ) ;
            ((ansi-emitter-emit-text emitter) out-text)
            (set-ansi-emitter-rendered! emitter end)
          ) ;let*
        ) ;if
      ) ;let*
    ) ;define

    (define (highlight-port-to-ansi-streaming in out def th . opts)
      (let* ((chunk-size (if (null? opts) 8192 (car opts)))
             (emit (if (> (length opts) 1) (cadr opts) (lambda (t) (display t out))))
             (emitter (make-ansi-structure-emitter def th emit))
             (stream-box (list #f))
             (stream
               (make-structure-stream def
                 (lambda (ev) (ansi-structure-emitter-feed! emitter (car stream-box) ev))
               ) ;make-structure-stream
             ) ;stream
            ) ;
        (set-car! stream-box stream)
        (let loop
          ()
          (let ((chunk (read-string chunk-size in)))
            (if (or (eof-object? chunk) (string-null? chunk))
              (begin
                (structure-stream-finish! stream)
                (ansi-structure-emitter-feed! emitter stream '(eof) #t)
              ) ;begin
              (begin
                (structure-stream-feed! stream chunk)
                (loop)
              ) ;begin
            ) ;if
          ) ;let
        ) ;let
      ) ;let*
    ) ;define

    (define (highlight-port-to-ansi-mode in out def th mode emit-block . opts)
      (let ((chunk-size (if (null? opts) 8192 (car opts))))
        (case mode
         ((block) (%highlight-port-to-ansi-block in out def th emit-block chunk-size))
         ((char)
          (highlight-port-to-ansi-streaming in
            out
            def
            th
            chunk-size
            (lambda (text) (emit-ansi-tokens text def th emit-block))
          ) ;highlight-port-to-ansi-streaming
         ) ;
         (else (error 'output-mode-error "Unknown output mode" mode))
        ) ;case
      ) ;let
    ) ;define

    (define (emit-ansi-tokens text def th emit-token)
      (let ((len (string-length text)))
        (let loop
          ((i 0))
          (if (< i len)
            (if (ansi-escape-at? text i len)
              (let ((end (ansi-escape-end text i len)))
                (if (ansi-reset-at? text i end)
                  (loop end)
                  (let ((rend (ansi-find-reset text end len)))
                    (emit-token (substring text i rend))
                    (loop rend)
                  ) ;let
                ) ;if
              ) ;let
              (let ((end (ansi-find-escape text (+ i 1) len)))
                (emit-token (substring text i end))
                (loop end)
              ) ;let
            ) ;if
          ) ;if
        ) ;let
      ) ;let
    ) ;define

    (define (ansi-escape-at? text i len)
      (and (< (+ i 1) len)
        (char=? (string-ref text i) (integer->char 27))
        (char=? (string-ref text (+ i 1)) #\[)
      ) ;and
    ) ;define

    (define (ansi-find-escape text from len)
      (let loop
        ((j from))
        (cond ((>= j len) len)
              ((char=? (string-ref text j) (integer->char 27)) j)
              (else (loop (+ j 1)))
        ) ;cond
      ) ;let
    ) ;define

    (define (ansi-find-reset text from len)
      (let loop
        ((j from))
        (cond ((>= j len) len)
              ((and (char=? (string-ref text j) (integer->char 27))
                 (ansi-reset-at? text j (ansi-escape-end text j len))
               ) ;and
               (ansi-escape-end text j len)
              ) ;
              (else (loop (+ j 1)))
        ) ;cond
      ) ;let
    ) ;define

    (define (ansi-escape-end text i len)
      (let loop
        ((j (+ i 2)))
        (if (or (>= j len) (char=? (string-ref text j) #\m))
          (if (< j len) (+ j 1) len)
          (loop (+ j 1))
        ) ;if
      ) ;let
    ) ;define

    (define (ansi-reset-at? text i end)
      (string=? (substring text i end) "\x1b;[0m")
    ) ;define

  ) ;begin
) ;define-library
