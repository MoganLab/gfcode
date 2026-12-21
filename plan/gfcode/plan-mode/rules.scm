(define-library (gfcode plan-mode rules)
  (export plan-lines step-done? plan-complete? planning-tools)
  (import (scheme base) (scheme char) (liii string) (liii list) (liii base))
  (begin
    ;; 规划态保留 write / edit：guard 临时叠加层负责把写入限制在系统临时目录，
    ;; 工作区与其他外部目录由 policy 拦截；自动模式仍排除 questionnaire。
    (define* (planning-tools tools (auto? #f))
      (filter
        (lambda (n)
          (member n
            (if auto?
              '("read" "edit" "write" "ls" "find" "grep" "bash" "web_search")
              '("read" "edit" "write" "ls" "find" "grep" "bash" "questionnaire"
                "web_search")
            ) ;if
          ) ;member
        ) ;lambda
        tools
      ) ;filter
    ) ;define*
    (define (numbered-step line)
      (let ((i (string-skip line char-numeric?)) (n (string-length line)))
        (and i
          (> i 0)
          (< (+ i 2) n)
          (memv (string-ref line i) '(#\. #\)))
          (char-whitespace? (string-ref line (+ i 1)))
          (string-trim-both (substring line (+ i 2) n))
        ) ;and
      ) ;let
    ) ;define
    (define (plan-lines text)
      (let loop
        ((ls (if (string? text) (string-split text "\n") '()))
         (previous '())
         (current #f)
        ) ;
        (if (null? ls)
          (if (pair? current) (reverse current) previous)
          (let* ((line (string-trim-both (car ls))) (step (and current (numbered-step line))))
            (cond
             ((member (string-downcase line) '("plan:" "**plan:**" "**plan**:"))
              (loop (cdr ls) (if (pair? current) (reverse current) previous) '())
             ) ;
             (step (loop (cdr ls) previous (cons step current)))
             (else (loop (cdr ls) previous current))
            ) ;cond
          ) ;let*
        ) ;if
      ) ;let
    ) ;define
    (define (words text)
      (string-tokenize
        (list->string
          (map (lambda (c) (if (char-alphanumeric? c) (char-downcase c) #\space))
            (string->list text)
          ) ;map
        ) ;list->string
      ) ;string-tokenize
    ) ;define
    (define (char-alphanumeric? c)
      (or (char-alphabetic? c) (char-numeric? c))
    ) ;define
    (define (starts-with-words? xs prefix)
      (or (null? prefix)
        (and (pair? xs)
          (equal? (car xs) (car prefix))
          (starts-with-words? (cdr xs) (cdr prefix))
        ) ;and
      ) ;or
    ) ;define
    (define (contains-phrase? xs phrases)
      (and (pair? xs)
        (or (any (lambda (p) (starts-with-words? xs p)) phrases)
          (contains-phrase? (cdr xs) phrases)
        ) ;or
      ) ;and
    ) ;define
    (define (step-done? text n)
      (and (string? text)
        (let ((num (number->string n)))
          (contains-phrase? (words text)
            (cons (list "done" num)
              (apply append
                (map (lambda (word) (list (list "step" num word) (list "step" num "is" word)))
                  '("done" "complete" "completed" "finished")
                ) ;map
              ) ;apply
            ) ;cons
          ) ;contains-phrase?
        ) ;let
      ) ;and
    ) ;define
    (define (plan-complete? text)
      (and (string? text)
        (contains-phrase? (words text)
          (apply append
            (map (lambda (word)
                   (list (list "plan" "is" word)
                     (list "plan" word)
                     (list "all" "steps" "are" word)
                     (list "all" "steps" word)
                     (list "every" "step" "is" word)
                   ) ;list
                 ) ;lambda
              '("done" "complete" "completed" "finished")
            ) ;map
          ) ;apply
        ) ;contains-phrase?
      ) ;and
    ) ;define
  ) ;begin
) ;define-library
