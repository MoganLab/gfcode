;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode app interactive views theme)
  (export %bg-user %fg-user %bg-pending %bg-success %bg-error %fg-title
    %fg-added %fg-removed %fg-output %fg-accent %fg-warning %fg-thinking
    %fg-border %fg-reset %bold-reset %fg-dim %italic %ansi-reset apply-card-bg
    %tool-diff-counts
  ) ;export
  (import (scheme base) (liii tui text-width) (gfcode view theme))
  (begin

    ;; pi dark 主题 dark.json 的 okhsl 精确换算值。
    (define %bg-user "\x1b;[48;2;33;59;73m")
    (define %fg-user "\x1b;[38;2;222;224;225m")
    (define %bg-pending "\x1b;[48;2;52;56;58m")
    (define %bg-success "\x1b;[48;2;37;65;49m")
    (define %bg-error "\x1b;[48;2;91;40;42m")
    (define %fg-title "\x1b;[1m\x1b;[38;2;222;224;225m")
    (define %fg-thinking "\x1b;[38;2;150;160;164m")
    (define %bold-reset "\x1b;[22m\x1b;[39m")

    ;; 补足可见宽度，padding 也包含在卡片背景色内。
    (define (%tool-diff-counts added removed)
      (string-append %fg-added
        "+"
        (number->string added)
        %fg-reset
        " "
        %fg-removed
        "-"
        (number->string removed)
        %fg-reset
      ) ;string-append
    ) ;define

    (define (apply-card-bg line width bg-code fg-code)
      (let* ((vlen (display-width line))
             (pad-needed (max 0 (- width vlen)))
             (padded (string-append line (make-string pad-needed #\space)))
            ) ;
        (string-append bg-code fg-code padded %ansi-reset)
      ) ;let*
    ) ;define

  ) ;begin
) ;define-library
