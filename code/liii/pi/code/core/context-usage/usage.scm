;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi code core context-usage usage)
  (import (scheme base) (liii base))
  (export pi-context-usage? make-pi-context-usage pi-context-usage-percent
    pi-context-usage-window pi-context-usage-known?
  ) ;export
  (begin

    (define*-record-type <pi-context-usage>
      (make-pi-context-usage (percent #f) (window 0) (known? #f))
      pi-context-usage?
      (percent pi-context-usage-percent)
      (window pi-context-usage-window)
      (known? pi-context-usage-known?)
    ) ;define*-record-type

  ) ;begin
) ;define-library
