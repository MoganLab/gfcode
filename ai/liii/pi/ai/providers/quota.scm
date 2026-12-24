;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; 额度耗尽（quota / usage limit）识别的共享工具
;;
;; 具体判定由各 provider 模块注册的处理函数完成（见 providers/<id>.scm），
;; 这里只提供它们可以复用的结构化解析工具：
;;   - 从错误响应 JSON 中提取候选错误标识与官方消息
;;   - 候选标识与码表匹配
;;   - 结果结构 <pi-quota-limit>
;;   - 默认实现：状态码 {403,429} + 码表命中
;;
;; 业务标识字段在各家并不统一，候选顺序为：
;;   error.code（智谱）、code、error.name、type、error.type（kimi）

(define-library (liii pi ai providers quota)
  (import (scheme base) (scheme char) (liii base) (liii string) (liii json))
  (export pi-quota-json-fields pi-quota-match-codes
    pi-quota-message-trailing-code pi-quota-error-message
    set-pi-quota-error-logger! pi-quota-limit pi-quota-limit?
    pi-quota-limit-kind pi-quota-limit-code pi-quota-limit-message
    pi-quota-error-result
  ) ;export
  (begin

    (define*-record-type <pi-quota-limit>
      (pi-quota-limit kind code (message #f))
      pi-quota-limit?
      (kind pi-quota-limit-kind)
      (code pi-quota-limit-code)
      (message pi-quota-limit-message)
    ) ;define*-record-type

    (define (%alist? obj)
      (and (pair? obj)
        (let loop
          ((xs obj))
          (cond ((null? xs) #t)
                ((pair? (car xs)) (loop (cdr xs)))
                (else #f)
          ) ;cond
        ) ;let
      ) ;and
    ) ;define

    (define (%val key obj default-val)
      (if (not (%alist? obj))
        default-val
        (let ((p (or (assoc key obj) (assoc (string->symbol key) obj))))
          (if (pair? p) (cdr p) default-val)
        ) ;let
      ) ;if
    ) ;define

    (define (%as-code obj)
      (cond ((string? obj) (string-trim-both obj))
            ((number? obj) (number->string obj))
            ((symbol? obj) (symbol->string obj))
            (else #f)
      ) ;cond
    ) ;define

    (define (%as-message obj)
      (cond ((string? obj) obj)
            (else #f)
      ) ;cond
    ) ;define

    (define (pi-quota-json-fields body-str)
      (let ((parsed (catch #t (lambda () (string->json body-str)) (lambda args #f))))
        (if (not (%alist? parsed))
          (cons '() #f)
          (let* ((err (%val "error" parsed #f))
                 (err-obj (if (%alist? err) err #f))
                 (raw-candidates (list (%val "code" parsed #f)
                                   (%val "code" err-obj #f)
                                   (%val "name" err-obj #f)
                                   (%val "type" parsed #f)
                                   (%val "type" err-obj #f)
                                 ) ;list
                 ) ;raw-candidates
                 (codes
                   (let loop
                     ((rest raw-candidates) (acc '()))
                     (cond ((null? rest) (reverse acc))
                           ((%as-code (car rest)) (loop (cdr rest) (cons (%as-code (car rest)) acc)))
                           (else (loop (cdr rest) acc))
                     ) ;cond
                   ) ;let
                 ) ;codes
                 (msg
                   (%as-message (or (%val "message" parsed #f)
                                  (%val "msg" parsed #f)
                                  (%val "message" err-obj #f)
                                  (%val "msg" err-obj #f)
                                  (if (string? err) err #f)
                                ) ;or
                   ) ;%as-message
                 ) ;msg
                ) ;
            (cons codes msg)
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    (define (pi-quota-match-codes codes table)
      (let loop
        ((rest codes))
        (cond ((null? rest) #f)
              ((assoc (car rest) table) => (lambda (entry) (cons (car rest) (cdr entry))))
              (else (loop (cdr rest)))
        ) ;cond
      ) ;let
    ) ;define

    (define (%ascii-digit? ch)
      (and (char>=? ch #\0) (char<=? ch #\9))
    ) ;define

    (define (pi-quota-message-trailing-code message)
      (if (not (string? message))
        #f
        (let* ((trimmed (string-trim-both message)) (len (string-length trimmed)))
          (if
            (or (= len 0) (not (char=? (string-ref trimmed (- len 1)) #\))))
            #f
            (let loop
              ((i (- len 2)) (acc '()))
              (cond ((< i 0) #f)
                    ((%ascii-digit? (string-ref trimmed i))
                     (loop (- i 1) (cons (string-ref trimmed i) acc))
                    ) ;
                    ((and (char=? (string-ref trimmed i) #\() (pair? acc)) (list->string acc))
                    (else #f)
              ) ;cond
            ) ;let
          ) ;if
        ) ;let*
      ) ;if
    ) ;define

    (define *quota-error-logger* #f)

    (define (set-pi-quota-error-logger! logger)
      (set! *quota-error-logger* logger)
    ) ;define

    (define (%quota-body-snippet body-str)
      (if (not (string? body-str))
        ""
        (let ((n 120))
          (if (<= (string-length body-str) n)
            body-str
            (string-append (substring body-str 0 n) "...")
          ) ;if
        ) ;let
      ) ;if
    ) ;define

    (define (pi-quota-error-message body-str)
      (catch #t
        (lambda () (json-ref (string->json body-str) "error" "message"))
        (lambda (tag . args)
          (if (procedure? *quota-error-logger*)
            (*quota-error-logger* (string-append "quota-parse-error"
                                    " tag="
                                    (if (symbol? tag) (symbol->string tag) "error")
                                    " body="
                                    (%quota-body-snippet body-str)
                                  ) ;string-append
            ) ;*quota-error-logger*
          ) ;if
          '()
        ) ;lambda
      ) ;catch
    ) ;define

    (define (pi-quota-error-result status-code body-str table)
      (if (or (= status-code 429) (= status-code 403))
        (let* ((fields (pi-quota-json-fields body-str))
               (hit (pi-quota-match-codes (car fields) table))
              ) ;
          (if (pair? hit) (pi-quota-limit (cdr hit) (car hit) (cdr fields)) #f)
        ) ;let*
        #f
      ) ;if
    ) ;define

  ) ;begin
) ;define-library
