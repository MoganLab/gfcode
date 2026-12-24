;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; 会话级 thinking level 纯函数设施：
;; 级别全集与循环切换对齐上游 pi 的 app.thinking.cycle（shift+tab），
;; 边框颜色对齐上游 pi dark 主题的 thinking 边框色实测值，
;; 编辑器边框与 Working spinner 共用同一颜色，随级别联动
(define-library (gfcode app interactive thinking)
  (export pi-thinking-levels pi-next-thinking-level pi-thinking-border-color)
  (import (scheme base) (liii string) (liii list) (liii pi ai thinking))
  (begin

    (define* (pi-next-thinking-level level (levels pi-thinking-levels))
      (if (null? levels)
        "off"
        (let ((idx (list-index (lambda (item) (equal? item level)) levels)))
          (if idx (list-ref levels (modulo (+ idx 1) (length levels))) "off")
        ) ;let
      ) ;if
    ) ;define*

    (define %thinking-colors
      '(("off" . "\x1b;[38;2;108;118;123m")
        ("minimal" . "\x1b;[38;2;104;128;141m")
        ("low" . "\x1b;[38;2;84;137;164m")
        ("medium" . "\x1b;[38;2;97;133;204m")
        ("high" . "\x1b;[38;2;151;118;229m")
        ("xhigh" . "\x1b;[38;2;222;84;193m")
        ("max" . "\x1b;[38;2;254;84;98m"))
    ) ;define

    (define (pi-thinking-border-color level)
      (let ((pair (assoc level %thinking-colors)))
        (if pair (cdr pair) (cdr (assoc "off" %thinking-colors)))
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
