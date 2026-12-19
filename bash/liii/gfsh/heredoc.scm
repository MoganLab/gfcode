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
;; See the License for the specific language governing permissions and limitations
;; under the License.
;;

;; heredoc <<MARKER 的正文读取：从 marker 后的换行起逐行收集，
;; 直到独占一行的 marker（或文本末尾）。正文整体消费，不经分词。
(define-library (liii gfsh heredoc)
  (import (scheme base) (scheme char) (liii string))
  (export read-heredoc)
  (begin

    (define (heredoc-read-body text p len marker)
      (let loop
        ((cur p) (acc '()))
        (if (>= cur len)
          (cons (apply string-append (reverse acc)) cur)
          (let* ((end
                   (let find-eol
                     ((e cur))
                     (if (or (= e len) (char=? (string-ref text e) #\newline)) e (find-eol (+ e 1)))
                   ) ;let
                 ) ;end
                 (line (substring text cur end))
                 (next-p (if (= end len) end (+ end 1)))
                ) ;
            (if (string=? line marker)
              (cons (apply string-append (reverse acc)) next-p)
              (loop next-p (cons (if (= end len) line (string-append line "\n")) acc))
            ) ;if
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    (define (read-heredoc-content text pos marker)
      (let ((len (string-length text)))
        (let loop
          ((p pos))
          (cond ((>= p len) (cons "" p))
                ((char=? (string-ref text p) #\newline)
                 (heredoc-read-body text (+ p 1) len marker)
                ) ;
                (else (loop (+ p 1)))
          ) ;cond
        ) ;let
      ) ;let
    ) ;define

    (define (quoted-marker? raw)
      (let ((n (string-length raw)))
        (and (>= n 2)
          (memv (string-ref raw 0) '(#\' #\"))
          (char=? (string-ref raw 0) (string-ref raw (- n 1)))
        ) ;and
      ) ;let
    ) ;define

    (define (read-heredoc text pos len)
      (let* ((p (+ pos 2))
             (p2
               (let skip-sp
                 ((cur p))
                 (if (and (< cur len) (memv (string-ref text cur) '(#\space
                                                                    #\tab)))
                   (skip-sp (+ cur 1))
                   cur
                 ) ;if
               ) ;let
             ) ;p2
             (p-end
               (let find-marker
                 ((cur p2))
                 (if (or (>= cur len) (char-whitespace? (string-ref text cur)))
                   cur
                   (find-marker (+ cur 1))
                 ) ;if
               ) ;let
             ) ;p-end
             (raw (substring text p2 p-end))
             (quoted? (quoted-marker? raw))
             (marker
               (if quoted? (substring raw 1 (- (string-length raw) 1)) raw)
             ) ;marker
             (res (read-heredoc-content text p-end marker))
            ) ;
        (values
          (if
            (or quoted? (not (string-contains? (car res) "$")))
            (list 'HEREDOC (car res))
            (list 'HEREDOC (car res) 'expand)
          ) ;if
          (cdr res)
        ) ;values
      ) ;let*
    ) ;define

  ) ;begin
) ;define-library
