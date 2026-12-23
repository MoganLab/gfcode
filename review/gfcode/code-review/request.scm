;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; 会话执行之前的准备逻辑：按是否显式指定文件区分 Diff Review 与 File Review，
;; 收集变更并构造审查参数与提示词。审查期间的“原工作区只读”约束改由 guard
;; 临时叠加层负责（见 (gfcode code-review policy)），本模块不再包装
;; execute-tool-call，也不再裁剪工具列表。

(define-library (gfcode code-review request)
  (import (scheme base)
    (liii pi code cli args)
    (liii pi code cli args query)
    (gfcode code-review diff)
    (gfcode code-review files)
    (gfcode code-review prompt)
    (gfcode code-review result)
  ) ;import
  (export pi-prepare-code-review pi-code-review-parsed)
  (begin

    (define %review-system-prompt
      "You are a code reviewer operating inside pi. Inspect and verify the code, then report findings in the format requested."
    ) ;define

    (define (%diff-collected->request collected notice)
      (make-review-session-request #f
        #f
        (pi-build-review-prompt collected)
        #f
        #f
        notice
        collected
        (cdr (assoc 'paths collected))
      ) ;make-review-session-request
    ) ;define

    (define (%diff-mode parsed cfg collector)
      (let* ((ref (or (pi-args-ref parsed 'review-ref) "main"))
             (staged (pi-args-ref parsed 'staged))
             (collected (collector :ref ref :staged staged :timeout (pi-resolve-timeout parsed cfg))
             ) ;collected
             (status (cdr (assoc 'status collected)))
            ) ;
        (cond
         ((eq? status 'error) (make-review-error (cdr (assoc 'message collected))))
         ((eq? status 'empty)
          (make-review-no-files (string-append "No changes against "
                                  (or ref "main")
                                  ". Make some changes first or specify file paths."
                                ) ;string-append
            #f
          ) ;make-review-no-files
         ) ;
         (else (%diff-collected->request collected #f))
        ) ;cond
      ) ;let*
    ) ;define

    (define (%files-mode parsed cfg collector file-records)
      (let* ((file-args (pi-args-ref parsed 'messages))
             (explicit (and (pair? file-args) file-args))
             (collected (collector
                          :ref     (or (pi-args-ref parsed 'review-ref) "main")
                          :staged  (pi-args-ref parsed 'staged)
                          :files   explicit
                          :timeout (pi-resolve-timeout parsed cfg)
                        ) ;collector
             ) ;collected
             (paths (cdr (assoc 'paths collected)))
             (notice (cdr (assoc 'message collected)))
            ) ;
        (if (null? paths)
          (make-review-no-files #f notice)
          (let ((records (file-records paths)))
            (make-review-session-request #f
              #f
              (pi-build-review-prompt records)
              #f
              #f
              notice
              records
              paths
            ) ;make-review-session-request
          ) ;let
        ) ;if
      ) ;let*
    ) ;define

    (define* (pi-prepare-code-review parsed
               cfg
               (diff-collector pi-collect-review-diff)
               (file-collector pi-collect-changed-files)
               (file-records pi-review-file-records)
             ) ;pi-prepare-code-review
      (let ((file-args (pi-args-ref parsed 'messages)))
        (if (and (pair? file-args) (not (null? file-args)))
          (%files-mode parsed cfg file-collector file-records)
          (%diff-mode parsed cfg diff-collector)
        ) ;if
      ) ;let
    ) ;define*

    (define (pi-code-review-parsed parsed)
      (if (pi-args-ref parsed 'system-prompt)
        parsed
        (pi-args-set parsed 'system-prompt %review-system-prompt)
      ) ;if
    ) ;define

  ) ;begin
) ;define-library
