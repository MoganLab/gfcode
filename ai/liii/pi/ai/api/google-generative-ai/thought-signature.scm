;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi ai api google-generative-ai thought-signature)
  (import (scheme base) (scheme char) (liii string) (liii pi ai message))
  (export gemini-valid-thought-signature?
    gemini-assistant-block->part
    gemini-requires-signature-sentinel?
  ) ;export
  (begin

    (define* (%val key obj (default-val #f))
      (let ((p
              (or (assoc key obj)
                (assoc (if (symbol? key) (symbol->string key) (string->symbol key)) obj)
              ) ;or
            ) ;p
           ) ;
        (if (pair? p) (cdr p) default-val)
      ) ;let
    ) ;define*

    (define GEMINI-SKIP-THOUGHT-SIGNATURE "skip_thought_signature_validator")

    (define (%extract-leading-digits s start)
      (let loop
        ((end start))
        (if (and (< end (string-length s)) (char-numeric? (string-ref s end)))
          (loop (+ end 1))
          (and (> end start) (string->number (substring s start end)))
        ) ;if
      ) ;let
    ) ;define

    (define (%gemini-major-version model-id)
      (let* ((s (if (string? model-id) (string-downcase model-id) ""))
             (prefices '("gemini-live-" "gemini-"))
            ) ;
        (let loop
          ((ps prefices))
          (cond ((null? ps) #f)
                ((string-starts? s (car ps))
                 (%extract-leading-digits s (string-length (car ps)))
                ) ;
                (else (loop (cdr ps)))
          ) ;cond
        ) ;let
      ) ;let*
    ) ;define

    (define (gemini-requires-signature-sentinel? model-id)
      (let ((v (%gemini-major-version model-id)))
        (and (number? v) (>= v 3))
      ) ;let
    ) ;define

    (define (gemini-valid-thought-signature? sig)
      (and (string? sig)
        (not (string-null? sig))
        (zero? (modulo (string-length sig) 4))
        (let loop
          ((i 0))
          (cond ((>= i (string-length sig)) #t)
                (else
                  (let ((c (string-ref sig i)))
                    (cond ((or (char-alphabetic? c) (char-numeric? c) (char=? c #\+) (char=? c #\/))
                           (loop (+ i 1))
                          ) ;
                          ((char=? c #\=)
                           (and (>= i (- (string-length sig) 2)) (loop (+ i 1)))
                          ) ;
                          (else #f)
                    ) ;cond
                  ) ;let
                ) ;else
          ) ;cond
        ) ;let
      ) ;and
    ) ;define

    (define (%resolve-thought-signature same-model? sig)
      (if (and same-model? (gemini-valid-thought-signature? sig)) sig #f)
    ) ;define

    (define* (gemini-assistant-block->part blk same-model? (model-id #f))
      (let* ((raw-blk blk)
             (blk (if (pi-block? blk) (pi-block->json blk) blk))
             (btype (%val 'type blk ""))
            ) ;
        (cond
         ((equal? btype "text")
          (let* ((t (%val 'text blk ""))
                 (sig (%resolve-thought-signature same-model?
                        (%val 'textSignature blk (%val 'text-signature blk #f))
                      ) ;%resolve-thought-signature
                 ) ;sig
                ) ;
            (if
              (or (not (string? t)) (and (string-null? (string-trim-both t)) (not sig)))
              #f
              (if sig
                (list (cons "thoughtSignature" sig) (cons "text" t))
                (list (cons "text" t))
              ) ;if
            ) ;if
          ) ;let*
         ) ;
         ((equal? btype "thinking")
          (let* ((th (%val 'thinking blk ""))
                 (sig (%resolve-thought-signature same-model?
                        (%val 'thinkingSignature blk (%val 'thinking-signature blk #f))
                      ) ;%resolve-thought-signature
                 ) ;sig
                 (empty? (or (not (string? th)) (string-null? (string-trim-both th))))
                ) ;
            (if same-model?
              (if (and empty? (not sig))
                #f
                (let ((base (list (cons "thought" #t) (cons "text" th))))
                  (if sig (cons (cons "thoughtSignature" sig) base) base)
                ) ;let
              ) ;if
              #f
            ) ;if
          ) ;let*
         ) ;
         ((equal? btype "toolCall")
          (let* ((ts (%resolve-thought-signature same-model?
                       (%val 'thoughtSignature blk (%val 'thought-signature blk #f))
                     ) ;%resolve-thought-signature
                 ) ;ts
                 (fc-obj
                   (list (cons "name" (%val 'name blk ""))
                     (cons "args"
                       (if (pi-tool-call-block? raw-blk)
                         (pi-tool-call-block-arguments raw-blk)
                         (%val 'arguments blk '())
                       ) ;if
                     ) ;cons
                     (cons "id" (%val 'id blk ""))
                   ) ;list
                 ) ;fc-obj
                 (part (list (cons "functionCall" fc-obj)))
                 (eff-sig (or ts
                            (and (gemini-requires-signature-sentinel? model-id)
                              GEMINI-SKIP-THOUGHT-SIGNATURE
                            ) ;and
                          ) ;or
                 ) ;eff-sig
                ) ;
            (if eff-sig (cons (cons "thoughtSignature" eff-sig) part) part)
          ) ;let*
         ) ;
         (else #f)
        ) ;cond
      ) ;let*
    ) ;define*

  ) ;begin
) ;define-library
