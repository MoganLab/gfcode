;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License.
;;

;; 工具渲染器共享的低层助手：参数取值与结果文本提取。
;; 供 (gfcode app interactive renderers) 与 (gfcode app interactive
;; question-renderer) 复用，避免两者互相依赖。
(define-library (gfcode app interactive renderers-helpers)
  (export get-tool-arg extract-result-text)
  (import (scheme base) (liii string) (liii list))
  (begin

    ;; 判断键是否匹配 (兼容 string 与 symbol)
    (define (key-matches? entry-key target-key)
      (or (equal? entry-key target-key)
        (and (symbol? target-key)
          (string? entry-key)
          (string=? (symbol->string target-key) entry-key)
        ) ;and
        (and (string? target-key)
          (symbol? entry-key)
          (string=? target-key (symbol->string entry-key))
        ) ;and
      ) ;or
    ) ;define

    ;; 安全获取 alist 中的参数
    (define* (get-tool-arg key args (default #f))
      (if (not (list? args))
        default
        (let ((pair (find (lambda (p) (and (pair? p) (key-matches? (car p) key))) args)))
          (if pair (cdr pair) default)
        ) ;let
      ) ;if
    ) ;define*

    ;; 从多种可能的工具返回结果结构中提取纯文本内容
    (define (extract-result-text res)
      (cond ((string? res) res)
            ((not res) "")
            ((vector? res)
             (if (> (vector-length res) 0) (extract-result-text (vector-ref res 0)) "")
            ) ;
            ((pair? res)
             (let ((t (or (assoc 'text res) (assoc "text" res))))
               (if t
                 (if (pair? t) (cdr t) (object->string t))
                 (let ((c (or (assoc 'content res) (assoc "content" res))))
                   (if c (extract-result-text (cdr c)) (object->string res))
                 ) ;let
               ) ;if
             ) ;let
            ) ;
            ((let ((c (catch #t (lambda () (res 'content)) (lambda args #f))))
               (and c (extract-result-text c))
             ) ;let
            ) ;
            ((let ((t (catch #t (lambda () (res 'text)) (lambda args #f))))
               (and t (extract-result-text t))
             ) ;let
            ) ;
            (else (object->string res))
      ) ;cond
    ) ;define

  ) ;begin
) ;define-library
