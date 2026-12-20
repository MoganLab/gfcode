;; Copyright (C) 2026 The Goldfish Scheme Authors. MIT License.
(define-library (gfcode view theme)
  (export %fg-output %fg-added %fg-removed %fg-border %fg-accent %fg-warning
    %italic %fg-reset %fg-dim %ansi-reset
  ) ;export
  (import (scheme base))
  (begin
    (define %fg-output "\x1b;[38;2;157;165;169m")
    (define %fg-added "\x1b;[38;2;104;183;141m")
    (define %fg-removed "\x1b;[38;2;234;127;129m")
    (define %fg-border "\x1b;[38;2;95;168;204m")
    (define %fg-accent "\x1b;[38;2;167;152;215m")
    (define %fg-warning "\x1b;[38;2;205;154;34m")
    (define %italic "\x1b;[3m")
    (define %fg-reset "\x1b;[39m")
    (define %fg-dim "\x1b;[38;2;126;136;142m")
    (define %ansi-reset "\x1b;[0m")
  ) ;begin
) ;define-library
