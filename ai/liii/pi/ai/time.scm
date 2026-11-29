;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi ai time)
  (import (scheme base) (liii string) (liii date-time))
  (export pi-iso-8601-utc-now pi-current-time-millis pi-current-time-seconds
    pi-current-monotonic-millis pi-current-monotonic-seconds
  ) ;export
  (begin

    (define (%pad-digits n width)
      (string-pad (number->string n) width #\0)
    ) ;define

    ;; 当前 UTC 的 POSIX 时间（精确有理数，含小数秒）
    (define (%current-utc-posix-time)
      (timestamp->utc-posix-time (current-utc-timestamp))
    ) ;define

    (define (pi-iso-8601-utc-now)
      (let* ((ts (current-utc-timestamp))
             (posix (timestamp->utc-posix-time ts))
             (year (number->string (timestamp-year ts)))
             (month (%pad-digits (timestamp-month ts) 2))
             (day (%pad-digits (timestamp-day ts) 2))
             (hour (%pad-digits (timestamp-hour ts) 2))
             (minute (%pad-digits (timestamp-minute ts) 2))
             (second (%pad-digits (floor (timestamp-second ts)) 2))
             (millis
               (%pad-digits
                 (floor (* 1000 (- posix (floor posix))))
                 3
               ) ;%pad-digits
             ) ;millis
            ) ;
        (string-append year "-" month "-" day "T" hour ":" minute ":" second "."
          millis "Z"
        ) ;string-append
      ) ;let*
    ) ;define

    (define (pi-current-time-millis)
      (floor (* 1000 (%current-utc-posix-time)))
    ) ;define

    (define (pi-current-time-seconds)
      (floor (%current-utc-posix-time))
    ) ;define

    (define (pi-current-monotonic-millis)
      (current-monotonic-millis)
    ) ;define

    (define (pi-current-monotonic-seconds)
      (current-monotonic-seconds)
    ) ;define

  ) ;begin
) ;define-library
