;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi code core extensions tool-def)
  (import (scheme base) (liii base) (liii error))
  (export make-extension-tool-def extension-tool-def? extension-tool-def-name
    extension-tool-def-description extension-tool-def-parameters
    extension-tool-def-execute extension-tool-def-snippet
    extension-tool-def-guidelines extension-tool-def-default-active?
    extension-tool-def-execution-mode extension-tool-def-render-call
    extension-tool-def-render-result
  ) ;export
  (begin

    (define*-record-type <extension-tool-def>
      (make-extension-tool-def name
        description
        parameters
        execute
        (snippet "")
        (guidelines '())
        (default-active? #f)
        ;; 工具级执行模式覆盖：'sequential 使所在批次整批串行；#f 跟随全局配置
        (execution-mode #f)
        ;; 可选工具渲染器：调用标题与结果摘要，签名见 (liii pi code core extensions render)
        (render-call #f)
        (render-result #f)
      ) ;make-extension-tool-def
      extension-tool-def?
      (name extension-tool-def-name)
      (description extension-tool-def-description)
      (parameters extension-tool-def-parameters)
      (execute extension-tool-def-execute)
      (snippet extension-tool-def-snippet)
      (guidelines extension-tool-def-guidelines)
      (default-active? extension-tool-def-default-active?)
      (execution-mode extension-tool-def-execution-mode)
      (render-call extension-tool-def-render-call)
      (render-result extension-tool-def-render-result)
    ) ;define*-record-type

    (let ((raw make-extension-tool-def))
      (set! make-extension-tool-def
        (lambda* (name description
                   parameters
                   execute
                   (snippet "")
                   (guidelines '())
                   (default-active? #f)
                   (execution-mode #f)
                   (render-call #f)
                   (render-result #f)
                 ) ;name
          (unless (and (string? name) (> (string-length name) 0))
            (type-error "make-extension-tool-def: name must be a non-empty string")
          ) ;unless
          (unless (string? description)
            (type-error "make-extension-tool-def: description must be a string")
          ) ;unless
          (unless (procedure? execute)
            (type-error "make-extension-tool-def: execute must be a procedure")
          ) ;unless
          (when (and render-call (not (procedure? render-call)))
            (type-error "make-extension-tool-def: render-call must be a procedure or #f")
          ) ;when
          (when (and render-result (not (procedure? render-result)))
            (type-error "make-extension-tool-def: render-result must be a procedure or #f")
          ) ;when
          (raw name
            description
            parameters
            execute
            snippet
            guidelines
            (and default-active? #t)
            execution-mode
            render-call
            render-result
          ) ;raw
        ) ;lambda*
      ) ;set!
    ) ;let

  ) ;begin
) ;define-library
