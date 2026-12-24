;;
;; Goldfish Scheme port Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode question index)
  (import (scheme base)
    (liii pi code core extensions)
    (gfcode question questionnaire)
  ) ;import
  (export extension)
  (begin

    (define (extension api . opt-context)
      (register-tool! api (questionnaire-definition))
      "question-loaded"
    ) ;define

  ) ;begin
) ;define-library
