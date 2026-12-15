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
    ;; 响应仅含身份字段（id/display_name/created_at/type），上下文规格与
    ;; 思考档位由本地模型文件维护，远端注入的路由与思考字段一律不接受。
    (define %minimax-url "https://api.minimaxi.com/anthropic/v1/models")
    (define (nonblank? value)
      (and (string? value) (not (string-null? (string-trim-both value))))
    ) ;define
    (define (require! ok)
      (unless ok
        (error 'catalog-error "Invalid or incomplete MiniMax model catalog")
      ) ;unless
    ) ;define
    (define (project obj)
      (let ((id (json-ref obj "id")) (name (json-ref obj "display_name")))
        (require!
          (and (equal? (json-ref obj "type") "model")
            (nonblank? id)
            (or (not (json-contains-key? obj "display_name")) (string? name))
          ) ;and
        ) ;require!
        `(("id" . ,id) ("name" . ,(if (nonblank? name) name id)))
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
