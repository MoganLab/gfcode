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
;; distributed under the License is distributed on an "AS IS" BASIS, WITHOUT
;; WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied. See the
;; License for the specific language governing permissions and limitations
;; under the License.
;;
;; 规则描述 record、上下文切换解析与规则匹配分发。
;; 各规则的 do-match 实现见 (liii highlight rule-matcher)。

(define-library (liii highlight rule)
  (import (scheme base)
    (scheme char)
    (liii base)
    (liii string)
    (liii hash-table)
    (liii highlight rule-matcher)
  ) ;import
  (export make-rule rule? rule-type rule-attribute rule-context-target rule-data
    rule-look-ahead? rule-first-non-space? rule-column rule-event
    parse-context-switch match-rule
  ) ;export
  (begin

    (define*-record-type <rule>
      (make-rule type
        attribute
        context-target
        (data #f)
        (look-ahead? #f)
        (first-non-space? #f)
        (column -1)
        (event #f)
      ) ;make-rule
      rule?
      (type rule-type)
      (attribute rule-attribute)
      (context-target rule-context-target)
      (data rule-data)
      (look-ahead? rule-look-ahead?)
      (first-non-space? rule-first-non-space?)
      (column rule-column)
      (event rule-event)
    ) ;define*-record-type

    (define (parse-pop-parens after pop-count loop)
      (let ((close-idx (string-index after #\))))
        (if close-idx
          (let* ((n-str (substring after 1 close-idx))
                 (n (or (string->number n-str) 1))
                 (rest (substring after (+ close-idx 1)))
                ) ;
            (if (string-starts? rest "!")
              (list 'pop (+ pop-count n) (substring rest 1))
              (loop rest (+ pop-count n))
            ) ;if
          ) ;let*
          (list 'pop (+ pop-count 1))
        ) ;if
      ) ;let
    ) ;define

    (define (parse-context-switch str)
      (cond
       ((or (not (string? str)) (string-null? str) (string=? str "#stay")) '(stay))
       (else
         (let loop
           ((s str) (pop-count 0))
           (cond
            ((string-starts? s "#pop")
             (let ((after (substring s 4)))
               (if (string-starts? after "(")
                 (parse-pop-parens after pop-count loop)
                 (if (string-starts? after "!")
                   (list 'pop (+ pop-count 1) (substring after 1))
                   (loop after (+ pop-count 1))
                 ) ;if
               ) ;if
             ) ;let
            ) ;
            ((> pop-count 0)
             (if (string-null? s)
               (list 'pop pop-count)
               (if (string-starts? s "!")
                 (list 'pop pop-count (substring s 1))
                 (list 'pop pop-count s)
               ) ;if
             ) ;if
            ) ;
            (else (list 'push s))
           ) ;cond
         ) ;let
       ) ;else
      ) ;cond
    ) ;define

    (define (%match-ordered-list text offset len)
      (let loop
        ((i offset))
        (cond ((>= (+ i 1) len) (%no-match offset))
              ((and (< (- i offset) 9) (char<=? #\0 (string-ref text i) #\9)) (loop (+ i 1)))
              ((and (> i offset)
                 (memv (string-ref text i) '(#\. #\)))
                 (memv (string-ref text (+ i 1)) '(#\space #\tab))
               ) ;and
               (let* ((start (+ i 2))
                      (pending (%match-string-detect "☐ " text start len))
                      (done (%match-string-detect "✓ " text start len))
                     ) ;
                 (%matched (max start (match-result-new-offset pending) (match-result-new-offset done))
                 ) ;%matched
               ) ;let*
              ) ;
              (else (%no-match offset))
        ) ;cond
      ) ;let
    ) ;define

    (define (match-rule r text offset text-len first-non-space)
      (if
        (and (>= (rule-column r) 0) (not (= (rule-column r) offset)))
        (%no-match offset)
        (if (and (rule-first-non-space? r) (> offset first-non-space))
          (%no-match offset)
          (case (rule-type r)
                ((detect-char) (%match-detect-char (rule-data r) text offset text-len))
                ((detect-2chars) (%match-detect-2chars (rule-data r) text offset text-len))
                ((any-char) (%match-any-char (rule-data r) text offset text-len))
                ((string-detect) (%match-string-detect (rule-data r) text offset text-len))
                ((word-detect)
                 (%match-word-detect (car (rule-data r))
                   (cdr (rule-data r))
                   text
                   offset
                   text-len
                 ) ;%match-word-detect
                ) ;
                ((keyword)
                 (%match-keyword (car (rule-data r)) (cdr (rule-data r)) text offset text-len)
                ) ;
                ((int) (%match-int (rule-data r) text offset text-len))
                ((float) (%match-json-number #t text offset text-len))
                ((decimal) (%match-json-number #f text offset text-len))
                ((hex) (%match-hex text offset text-len))
                ((json-escape-char) (%match-json-escape-char text offset text-len))
                ((json-escape-error) (%match-json-escape-error text offset text-len))
                ((ordered-list) (%match-ordered-list text offset text-len))
                ((detect-spaces) (%match-detect-spaces text offset text-len))
                ((detect-identifier)
                 (%match-detect-identifier (rule-data r) text offset text-len)
                ) ;
                ((charset-run)
                 (%match-charset-run (car (rule-data r))
                   (cdr (rule-data r))
                   text
                   offset
                   text-len
                 ) ;%match-charset-run
                ) ;
                ((include-rules) (%matched offset))
                (else (%no-match offset))
          ) ;case
        ) ;if
      ) ;if
    ) ;define

  ) ;begin
) ;define-library
