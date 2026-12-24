;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; 页脚右下角模型标签组装：普通供应商 (provider) model • level；
;; all-in-one 伪模型精简为 all-in-one/<chain-id>，实际节点追加 -> 节点。
;; 纯函数层：只依赖入参，不依赖页脚状态记录，避免与 footer 循环依赖。
(define-library (gfcode app interactive footer-model)
  (export pi-footer-model-label pi-footer-model-part pi-footer-right-part)
  (import (scheme base) (liii string))
  (begin

    (define (pi-footer-model-label model-id thinking-level supports-thinking?)
      (if supports-thinking?
        (let ((tl (if (string? thinking-level) (string-trim-both thinking-level) "")))
          (cond ((string-null? tl) model-id)
                ((string=? tl "off") (string-append model-id " • thinking off"))
                (else (string-append model-id " • " tl))
          ) ;cond
        ) ;let
        model-id
      ) ;if
    ) ;define

    (define (pi-footer-model-part provider model thinking-level
              supports-thinking? active-node
            ) ;pi-footer-model-part
      (let* ((aio? (equal? provider "all-in-one"))
             (base (if aio?
                     (string-append "all-in-one/" (or model ""))
                     (string-append (%provider-prefix provider)
                       (pi-footer-model-label model thinking-level supports-thinking?)
                     ) ;string-append
                   ) ;if
             ) ;base
             (node (%active-node-label active-node))
            ) ;
        (if node (string-append base " -> " node) base)
      ) ;let*
    ) ;define

    (define (pi-footer-right-part provider model thinking-level
              supports-thinking? active-node
            ) ;pi-footer-right-part
      (pi-footer-model-part provider model thinking-level supports-thinking?
        active-node
      ) ;pi-footer-model-part
    ) ;define

    (define (%provider-prefix provider)
      (if (and provider (not (string-null? provider)))
        (string-append "(" provider ") ")
        ""
      ) ;if
    ) ;define

    (define (%active-node-label node)
      (if
        (not
          (and (pair? node) (string? (cadr node)) (not (string-null? (cadr node))))
        ) ;not
        #f
        (let* ((p (car node))
               (m (cadr node))
               (tl (if (>= (length node) 3) (caddr node) "off"))
               (supports? (if (>= (length node) 5) (list-ref node 4) #t))
              ) ;
          (string-append (%provider-prefix (and (string? p) p))
            (pi-footer-model-label m tl supports?)
          ) ;string-append
        ) ;let*
      ) ;if
    ) ;define

  ) ;begin
) ;define-library
