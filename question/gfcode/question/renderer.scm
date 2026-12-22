;;
;; Goldfish Scheme port Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; question 工具的调用标题与结果摘要渲染：对齐 pi questionnaire
;; 的 renderCall / renderResult。从工具结果中提取 details.answers /
;; details.cancelled 生成可读摘要；缺 details 时返回 #f 交通用文本降级。
(define-library (gfcode question renderer)
  (export format-question-call-segments format-question-result-lines
    extract-result-text)
  (import (scheme base)
    (liii string)
    (liii json)
    (liii list)
  ) ;import
  (begin

    ;; 兼容 #t/#f 与符号 'true/'false（questionnaire.scm 直接用符号，
    ;; JSON 往返后变为 #t/#f）
    (define (%json-bool v)
      (cond ((eq? v #t) #t)
            ((eq? v 'true) #t)
            (else #f)
      ) ;cond
    ) ;define

    ;; question 工具标题（对齐 pi questionnaire.renderCall）：
    ;; 粗体 "question" + muted 题数 + muted (标签列表)；
    ;; 标签缺失回退到问题 id，缺省题数回退为 0
    (define (format-question-call-segments args)
      (let* ((qs (if (list? args) (get-tool-arg "questions" args #f) #f))
             (vec (if (vector? qs) qs #()))
             (count (vector-length vec))
             (noun (if (= count 1) "question" "questions"))
             (labels
               (string-join
                 (filter string?
                   (map (lambda (q) (or (json-ref-string q "label" #f) (json-ref-string q "id" #f)))
                     (vector->list vec)
                   ) ;map
                 ) ;filter
                 ", "
               ) ;string-join
             ) ;labels
            ) ;
        (if (string-null? labels)
          (list (cons 'bold "question")
            (cons 'muted (string-append " " (number->string count) " " noun))
          ) ;list
          (list (cons 'bold "question")
            (cons 'muted (string-append " " (number->string count) " " noun))
            (cons 'muted (string-append " (" labels ")"))
          ) ;list
        ) ;if
      ) ;let*
    ) ;define

    ;; 从工具结果中取 details 字段：兼容 alist / JSON 字符串键的 details，
    ;; 缺失或损坏时返回 #f。
    (define (extract-result-details res)
      (catch #t
        (lambda ()
          (let* ((obj
                   (cond
                    ((and (pair? res) (or (assoc 'content res) (assoc "content" res))) res)
                    ((pair? res) res)
                    (else #f)
                   ) ;cond
                 ) ;obj
                 (d
                   (if obj
                     (or (assoc 'details obj) (assoc "details" obj))
                     (catch #t
                       (lambda () (let ((v (res 'details))) (and v (cons 'details v))))
                       (lambda args #f)
                     ) ;catch
                   ) ;if
                 ) ;d
                ) ;
            (and (pair? d) (cdr d))
          ) ;let*
        ) ;lambda
        (lambda args #f)
      ) ;catch
    ) ;define

    ;; 单个答案摘要：选项答案 "✓ id: index. label"，自定义答案 "✓ id: label"
    (define (%format-question-answer a)
      (let* ((id (json-ref-string a "id" "?"))
             (label (json-ref-string a "label" ""))
             (index (json-ref a "index"))
             (custom (%json-bool (json-ref a "wasCustom")))
            ) ;
        (cond (custom (string-append "✓ " id ": " label))
              ((number? index)
               (string-append "✓ " id ": " (number->string index) ". " label)
              ) ;
              (else (string-append "✓ " id ": " label))
        ) ;cond
      ) ;let*
    ) ;define

    ;; question 工具结果摘要（对齐 pi questionnaire.renderResult）：
    ;; 取 details.answers / details.cancelled；取消显示 "Cancelled"；
    ;; 否则每行一项答案。缺 details 返回 #f 交文本降级。
    (define (format-question-result-lines result)
      (let ((details (extract-result-details result)))
        (if (not details)
          #f
          (let* ((cancelled (%json-bool (json-ref details "cancelled")))
                 (answers
                   (let ((a (json-ref details "answers")))
                     (if (vector? a) a #f)
                   ) ;let
                 ) ;answers
                ) ;
            (cond (cancelled '("Cancelled"))
                  ((or (not answers) (zero? (vector-length answers)))
                   (let ((text (string-trim-both (extract-result-text result))))
                     (if (string-null? text) '() (string-split text "\n"))
                   ) ;let
                  ) ;
                  (else (vector->list (vector-map %format-question-answer answers)))
            ) ;cond
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    ;; 从多种可能的工具返回结果结构中提取纯文本内容（与 app
    ;; renderers-helpers 同义，插件内自备，避免反向依赖 app）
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
            (else (object->string res))
      ) ;cond
    ) ;define

    ;; 安全获取 alist 中的参数：兼容 string 与 symbol 键
    (define* (get-tool-arg key args (default #f))
      (if (not (list? args))
        default
        (let ((pair (find (lambda (p)
                            (and (pair? p)
                              (or (equal? (car p) key)
                                (and (symbol? key)
                                  (string? (car p))
                                  (string=? (symbol->string key) (car p))
                                ) ;and
                                (and (string? key)
                                  (symbol? (car p))
                                  (string=? key (symbol->string (car p)))
                                ) ;and
                              ) ;or
                            ) ;and
                          ) ;lambda
                   args
                 ) ;find
             ) ;pair
          ) ;
          (if pair (cdr pair) default)
        ) ;let
      ) ;if
    ) ;define*

  ) ;begin
) ;define-library
