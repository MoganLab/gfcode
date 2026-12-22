;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode app interactive extension-ui-state)
  (export make-extension-ui-state extension-ui-state? extension-ui-state-answers
    extension-ui-state-ref extension-ui-state-set! extension-ui-state-remove!
    extension-ui-state-values
  ) ;export
  (import (scheme base) (liii list))
  (begin

    (define-record-type <extension-ui-state>
      (%make-extension-ui-state answers items)
      extension-ui-state?
      (answers extension-ui-state-answers)
      (items %extension-ui-state-items %extension-ui-state-items-set!)
    ) ;define-record-type

    (define (make-extension-ui-state answers)
      (%make-extension-ui-state answers '())
    ) ;define

    (define (extension-ui-state-ref state kind title)
      (let ((p (assoc (cons kind title) (%extension-ui-state-items state))))
        (and p (cdr p))
      ) ;let
    ) ;define

    (define (extension-ui-state-remove! state kind title)
      (let ((id (cons kind title)))
        (%extension-ui-state-items-set! state
          (remove (lambda (p) (equal? id (car p))) (%extension-ui-state-items state))
        ) ;%extension-ui-state-items-set!
      ) ;let
    ) ;define

    (define (extension-ui-state-set! state kind title value)
      (if (not value)
        (extension-ui-state-remove! state kind title)
        (let ((id (cons kind title)))
          (let ((items
                  (remove (lambda (p) (equal? id (car p))) (%extension-ui-state-items state))
                ) ;items
               ) ;
            (%extension-ui-state-items-set! state (append items (list (cons id value))))
          ) ;let
        ) ;let
      ) ;if
    ) ;define

    (define (extension-ui-state-values state)
      (map cdr (%extension-ui-state-items state))
    ) ;define

  ) ;begin
) ;define-library
