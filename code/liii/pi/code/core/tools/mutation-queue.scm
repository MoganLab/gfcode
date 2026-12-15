;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;; Licensed under the MIT License
;;

;; 同文件修改的批次内排队：调用准备阶段按源顺序取得 token，执行时仅队首
;; token 可运行。路径经 path-resolve 归一化；Windows 另统一分隔符和大小写。
(define-library (liii pi code core tools mutation-queue)
  (import (scheme base)
    (scheme char)
    (liii string)
    (liii list)
    (liii os)
    (liii path)
    (liii pi code core tools read)
  ) ;import
  (export pi-file-mutation-key pi-file-mutation-acquire!
    pi-file-mutation-release! pi-file-mutation-ready? pi-file-mutation-reset!
  ) ;export
  (begin

    (define-record-type <mutation-token>
      (make-mutation-token key)
      mutation-token?
      (key mutation-token-key)
    ) ;define-record-type

    (define *queues* '())

    (define (pi-file-mutation-key raw-path cwd)
      (unless (string? raw-path)
        (error 'type-error "raw-path must be a string")
      ) ;unless
      (unless (string? cwd)
        (error 'type-error "cwd must be a string")
      ) ;unless
      (let ((normalized (string-replace (pi-resolve-path raw-path cwd) "\\" "/")))
        (if (os-windows?) (string-downcase normalized) normalized)
      ) ;let
    ) ;define

    (define (%queue key)
      (let ((entry (assoc key *queues*)))
        (if entry (cdr entry) '())
      ) ;let
    ) ;define

    (define (%set-queue! key tokens)
      (set! *queues*
        (if (null? tokens)
          (filter
            (lambda (entry) (not (equal? (car entry) key)))
            *queues*
          ) ;filter
          (cons (cons key tokens)
            (filter
              (lambda (entry) (not (equal? (car entry) key)))
              *queues*
            ) ;filter
          ) ;cons
        ) ;if
      ) ;set!
    ) ;define

    (define (pi-file-mutation-acquire! key)
      (unless (string? key)
        (error 'type-error "key must be a string")
      ) ;unless
      (let ((token (make-mutation-token key)))
        (%set-queue! key (append (%queue key) (list token)))
        token
      ) ;let
    ) ;define

    (define (pi-file-mutation-ready? token)
      (unless (mutation-token? token)
        (error 'type-error "token must be a mutation token")
      ) ;unless
      (let ((tokens (%queue (mutation-token-key token))))
        (if (pair? tokens) (eq? (car tokens) token) #f)
      ) ;let
    ) ;define

    (define (pi-file-mutation-release! token)
      (unless (mutation-token? token)
        (error 'type-error "token must be a mutation token")
      ) ;unless
      (let ((key (mutation-token-key token)))
        (%set-queue! key (filter (lambda (item) (not (eq? item token))) (%queue key)))
      ) ;let
    ) ;define

    (define (pi-file-mutation-reset!)
      (set! *queues* '())
    ) ;define

  ) ;begin
) ;define-library
