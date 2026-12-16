;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;; Licensed under the MIT License
;;

;; 同文件修改的批次内排队：调用方按批次创建队列对象，准备阶段按源顺序
;; 取得 token，执行时仅队首 token 可运行。token 持有队列引用，ready? /
;; release! 只需 token 本身。路径经 path-resolve 归一化；Windows 另统一
;; 分隔符和大小写。
(define-library (liii pi code core tools mutation-queue)
  (import (scheme base)
    (scheme char)
    (liii string)
    (liii list)
    (liii os)
    (liii path)
    (liii pi code core tools read)
  ) ;import
  (export pi-make-file-mutation-queue pi-file-mutation-key
    pi-file-mutation-acquire! pi-file-mutation-release! pi-file-mutation-ready?
  ) ;export
  (begin

    (define-record-type <mutation-queue>
      (%make-mutation-queue entries)
      mutation-queue?
      (entries mutation-queue-entries %set-mutation-queue-entries!)
    ) ;define-record-type

    (define (pi-make-file-mutation-queue)
      (%make-mutation-queue '())
    ) ;define

    (define-record-type <mutation-token>
      (make-mutation-token queue key)
      mutation-token?
      (queue mutation-token-queue)
      (key mutation-token-key)
    ) ;define-record-type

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

    (define (%queue-tokens queue key)
      (let ((entry (assoc key (mutation-queue-entries queue))))
        (if entry (cdr entry) '())
      ) ;let
    ) ;define

    (define (%set-queue-tokens! queue key tokens)
      (%set-mutation-queue-entries! queue
        (let ((rest
                (filter
                  (lambda (entry) (not (equal? (car entry) key)))
                  (mutation-queue-entries queue)
                ) ;filter
              ) ;rest
             ) ;
          (if (null? tokens) rest (cons (cons key tokens) rest))
        ) ;let
      ) ;%set-mutation-queue-entries!
    ) ;define

    (define (pi-file-mutation-acquire! queue key)
      (unless (mutation-queue? queue)
        (error 'type-error "queue must be a mutation queue")
      ) ;unless
      (unless (string? key)
        (error 'type-error "key must be a string")
      ) ;unless
      (let ((token (make-mutation-token queue key)))
        (%set-queue-tokens! queue key (append (%queue-tokens queue key) (list token)))
        token
      ) ;let
    ) ;define

    (define (pi-file-mutation-ready? token)
      (unless (mutation-token? token)
        (error 'type-error "token must be a mutation token")
      ) ;unless
      (let ((tokens (%queue-tokens (mutation-token-queue token) (mutation-token-key token)))
           ) ;
        (if (pair? tokens) (eq? (car tokens) token) #f)
      ) ;let
    ) ;define

    (define (pi-file-mutation-release! token)
      (unless (mutation-token? token)
        (error 'type-error "token must be a mutation token")
      ) ;unless
      (let ((queue (mutation-token-queue token)) (key (mutation-token-key token)))
        (%set-queue-tokens! queue
          key
          (filter (lambda (item) (not (eq? item token))) (%queue-tokens queue key))
        ) ;%set-queue-tokens!
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
