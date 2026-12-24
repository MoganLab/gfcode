;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; /plan 命令参数的严格解析，供 plan 域 lifecycle 与 app 域前台
;; plan-control 共用（app 域不依赖 plan 域，plan 域可依赖 app 域）。
(define-library (gfcode app interactive plan-args)
  (export parse-plan-command-args plan-command-arg-error?)
  (import (scheme base) (liii string))
  (begin

    ;; 返回 (values quit? auto? do? error)。
    ;; 合法输入 error 为 #f；非法时 error 为用法说明字符串，其余值为 #f。
    ;; 调用方必须在产生任何副作用前依据 error 拒绝并提示用法。
    (define (parse-plan-command-args text)
      (let ((trim (string-trim-both (if (string? text) text ""))))
        (cond ((string-null? trim) (values #f #f #f #f))
              ((equal? trim "--auto") (values #f #t #f #f))
              ((equal? trim "--quit") (values #t #f #f #f))
              ((equal? trim "--do") (values #f #f #t #f))
              (else (values #f
                      #f
                      #f
                      (string-append "Unknown /plan argument: "
                        trim
                        ". Usage: /plan [--auto | --quit | --do]"
                      ) ;string-append
                    ) ;values
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define (plan-command-arg-error? error)
      (and (string? error) (not (string-null? error)))
    ) ;define

  ) ;begin
) ;define-library
