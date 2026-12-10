;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; 临时叠加层：宿主（如 code-review 的只读审查会话）可以在既有三层 policy
;; 之上临时叠加内置规则库里的若干 rule-id，作用域结束后自动恢复。
;; 叠加层只追加/覆盖规则，不改写三层配置，也不落盘任何文件。

(define-library (gfcode guard overlay)
  (import (scheme base) (gfcode guard config) (gfcode guard types))
  (export sh-guard-overlay-rule-ids sh-guard-push-rule-ids!
    sh-guard-pop-rule-ids! sh-guard-with-rule-ids sh-guard-overlay-policy
  ) ;export
  (begin

    ;; 栈：最近一次 push 在表头，作用域嵌套时内层优先。
    (define %overlay-stack '())

    (define (error-message key args)
      (if (and (pair? args) (string? (car args)))
        (car args)
        (object->string (cons key args))
      ) ;if
    ) ;define

    ;; 当前生效的 rule-id 列表：内层优先，重复 id 只保留最内层的一次。
    (define (sh-guard-overlay-rule-ids)
      (let loop
        ((rest (apply append %overlay-stack)) (seen '()) (acc '()))
        (cond ((null? rest) (reverse acc))
              ((member (car rest) seen) (loop (cdr rest) seen acc))
              (else (loop (cdr rest) (cons (car rest) seen) (cons (car rest) acc)))
        ) ;cond
      ) ;let
    ) ;define

    (define (sh-guard-push-rule-ids! rule-ids)
      (set! %overlay-stack (cons rule-ids %overlay-stack))
    ) ;define

    (define (sh-guard-pop-rule-ids!)
      (set! %overlay-stack (if (pair? %overlay-stack) (cdr %overlay-stack) '()))
    ) ;define

    ;; 作用域式开启：thunk 正常返回或抛异常都保证弹出。
    (define (sh-guard-with-rule-ids rule-ids thunk)
      (dynamic-wind (lambda () (sh-guard-push-rule-ids! rule-ids))
        thunk
        (lambda () (sh-guard-pop-rule-ids!))
      ) ;dynamic-wind
    ) ;define

    ;; 把当前叠加层合并进 base policy：同 id 规则覆盖 base。
    ;; base 已有配置错误时原样返回；叠加规则加载失败按 fail-closed 处理。
    (define (sh-guard-overlay-policy base)
      (let ((ids (sh-guard-overlay-rule-ids)))
        (cond ((null? ids) base)
              ((sh-guard-policy-config-error base) base)
              (else
                (catch #t
                  (lambda ()
                    (sh-guard-merge-policies base
                      (make-sh-guard-policy (map sh-guard-load-rule-by-id ids) #f)
                    ) ;sh-guard-merge-policies
                  ) ;lambda
                  (lambda (key . args)
                    (make-sh-guard-policy '()
                      (string-append "Guard overlay configuration error: " (error-message key args))
                    ) ;make-sh-guard-policy
                  ) ;lambda
                ) ;catch
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
