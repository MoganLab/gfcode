;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi ai models remote minimax-cn)
  (export %minimax-decode %minimax-url)
  (import (scheme base) (liii json) (liii list) (liii string))
  (begin
    ;; Anthropic 兼容模型列表端点（GET /anthropic/v1/models），Coding Plan
    ;; 订阅 Key 与按量付费 Key 共用；请求走 Authorization: Bearer（%catalog-get）。
    ;; 响应仅提供身份字段。按已知 ID 声明思考能力，忽略远端路由和思考字段。
    (define %minimax-url "https://api.minimaxi.com/anthropic/v1/models")
    (define (nonblank? value)
      (and (string? value) (not (string-null? (string-trim-both value))))
    ) ;define
    (define (require! ok)
      (unless ok
        (error 'catalog-error "Invalid or incomplete MiniMax model catalog")
      ) ;unless
    ) ;define
    (define (thinking id)
      (if (member id '("MiniMax-M3.1-Flash" "MiniMax-M4"))
        '(("reasoning" . true)
          ("compat" ("thinkingFormat" . "output_config.effort"))
          ("thinkingLevelMap"
           ("low" . "low")
           ("medium" . "medium")
           ("high" . "high")
           ("xhigh" . "xhigh")
           ("max" . "max")))
        '()
      ) ;if
    ) ;define
    (define (project obj)
      (let ((id (json-ref obj "id")) (name (json-ref obj "display_name")))
        (require!
          (and (equal? (json-ref obj "type") "model")
            (nonblank? id)
            (or (not (json-contains-key? obj "display_name")) (string? name))
          ) ;and
        ) ;require!
        `(("id" . ,id)
          ("name" . ,(if (nonblank? name) name id))
          ,@(thinking id))
      ) ;let
    ) ;define
    (define (%minimax-decode text)
      (let* ((obj (string->json text)) (rows (json-ref obj "data")))
        (require!
          (and (vector? rows)
            (every (lambda (key) (member (json-ref obj key) '(() null false #f
                                                              "")))
              '("has_more" "truncated" "next_cursor" "next_page" "next")
            ) ;every
          ) ;and
        ) ;require!
        (list->vector (map project (vector->list rows)))
      ) ;let*
    ) ;define
  ) ;begin
) ;define-library
