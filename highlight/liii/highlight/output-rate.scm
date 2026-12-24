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

(define-library (liii highlight output-rate)
  (import (scheme base) (scheme time) (liii base) (liii time) (liii string))
  (export make-rate-limited-sink rate-limited-sink? rate-limited-sink-write!
    rate-limited-sink-set-rate! rate-limited-sink-flush!
    rate-limited-sink-write-units!
  ) ;export
  (begin

    (define (%default-clock)
      (current-second)
    ) ;define

    (define (%default-sleep seconds)
      (if (> seconds 0) (sleep seconds))
    ) ;define

    (define*-record-type <rate-limited-sink>
      (make-rate-limited-sink out
        (rate #f)
        (burst 80)
        (clock %default-clock)
        (sleep-fn %default-sleep)
        (tokens burst)
        (last-time #f)
      ) ;make-rate-limited-sink
      rate-limited-sink?
      (out sink-out)
      (rate sink-rate set-sink-rate!)
      (burst sink-burst)
      (clock sink-clock)
      (sleep-fn sink-sleep-fn)
      (tokens sink-tokens set-sink-tokens!)
      (last-time sink-last-time set-sink-last-time!)
    ) ;define*-record-type

    (define (%refill! sink now cap)
      (let ((last (sink-last-time sink)) (rate (sink-rate sink)))
        (if (not last)
          (set-sink-last-time! sink now)
          (let* ((elapsed (max 0 (- now last)))
                 (current (min cap (+ (sink-tokens sink) (* elapsed rate))))
                ) ;
            (set-sink-last-time! sink now)
            (set-sink-tokens! sink current)
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    (define (%available sink . target)
      (let ((now ((sink-clock sink)))
            (cap (if (null? target) (sink-burst sink) (max (sink-burst sink) (car target))))
           ) ;
        (%refill! sink now cap)
        (sink-tokens sink)
      ) ;let
    ) ;define

    (define (rate-limited-sink-set-rate! sink rate)
      (if
        (and rate (or (not (number? rate)) (<= rate 0)))
        (error 'output-rate-error "Rate must be a positive number or #f" rate)
      ) ;if
      (set-sink-rate! sink rate)
      (set-sink-last-time! sink #f)
      (set-sink-tokens! sink (sink-burst sink))
    ) ;define

    (define (%ansi-safe-length text n)
      (let ((len (string-length text)))
        (let loop
          ((i 0))
          (if (>= i n)
            n
            (if
              (and (< (+ i 1) len)
                (char=? (string-ref text i) (integer->char 27))
                (char=? (string-ref text (+ i 1)) #\[)
              ) ;and
              (let escape
                ((j (+ i 2)))
                (cond ((>= j len) len)
                      ((char=? (string-ref text j) #\m) (if (< n (+ j 1)) (+ j 1) (loop (+ j 1))))
                      (else (escape (+ j 1)))
                ) ;cond
              ) ;let
              (loop (+ i 1))
            ) ;if
          ) ;if
        ) ;let
      ) ;let
    ) ;define

    (define (%write-batch sink rest avail)
      (let* ((requested
               (min (string-length rest) (max 1 (exact (floor avail))))
             ) ;requested
             (n (%ansi-safe-length rest requested))
             (piece (substring rest 0 n))
            ) ;
        (display piece (sink-out sink))
        (set-sink-tokens! sink (- (sink-tokens sink) n))
        (substring rest n (string-length rest))
      ) ;let*
    ) ;define

    (define (rate-limited-sink-write! sink text)
      (let loop
        ((rest text))
        (cond ((string-null? rest) #t)
              ((not (sink-rate sink)) (display rest (sink-out sink)) #t)
              ((< (%available sink) 1)
               ((sink-sleep-fn sink) (/ (- 1 (%available sink)) (sink-rate sink)))
               (loop rest)
              ) ;
              (else (loop (%write-batch sink rest (%available sink))))
        ) ;cond
      ) ;let
    ) ;define

    (define (%wait-units! sink units)
      (let loop
        ()
        (if (and (sink-rate sink) (< (%available sink units) units))
          (begin
           ((sink-sleep-fn sink)
            (if (sink-rate sink) (/ (- units (%available sink units)) (sink-rate sink)) 0)
           ) ;
           (loop)
          ) ;begin
        ) ;if
      ) ;let
    ) ;define

    (define (rate-limited-sink-write-units! sink text units)
      (if (not (sink-rate sink))
        (display text (sink-out sink))
        (begin
          (%wait-units! sink units)
          (display text (sink-out sink))
          (set-sink-tokens! sink (- (sink-tokens sink) units))
        ) ;begin
      ) ;if
    ) ;define

    (define (rate-limited-sink-flush! sink)
      (flush-output-port (sink-out sink))
    ) ;define

  ) ;begin
) ;define-library
