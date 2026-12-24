;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; 工具渲染与自定义组件协议记录。
;;
;; 与执行接口分离：工具定义可选携带 render-call / render-result（见
;; (liii pi code core extensions tool-def)），宿主通过这些记录把渲染参数、
;; 主题与组件契约交给插件，不依赖位置敏感的 list/alist。

(define-library (liii pi code core extensions render)
  (import (scheme base) (liii base) (liii error))
  (export make-tool-render-context tool-render-context? tool-render-context-args
    tool-render-context-tool-call-id tool-render-context-invalidate
    tool-render-context-state tool-render-context-cwd
    tool-render-context-execution-started? tool-render-context-args-complete?
    tool-render-context-is-partial? tool-render-context-expanded?
    tool-render-context-show-images? tool-render-context-is-error?
    tool-render-context-duration-ms tool-render-context-output-pad
    make-tool-render-result-options tool-render-result-options?
    tool-render-result-options-expanded? tool-render-result-options-is-partial?
    make-extension-theme extension-theme? extension-theme-fg
    make-extension-component extension-component? extension-component-render
    extension-component-handle-input extension-component-handle-mouse
    extension-component-invalidate extension-component-cursor-position
    make-extension-component-factory extension-component-factory?
    extension-component-factory-name extension-component-factory-source
    extension-component-factory-make make-extension-custom-request
    extension-custom-request? extension-custom-request-id
    extension-custom-request-factory-name extension-custom-request-args
    extension-custom-request-reply make-extension-custom-response
    extension-custom-response? extension-custom-response-id
    extension-custom-response-value
  ) ;export
  (begin

    (define*-record-type <tool-render-context>
      (make-tool-render-context (args #f)
        (tool-call-id #f)
        (invalidate #f)
        (state #f)
        (cwd ".")
        (execution-started? #f)
        (args-complete? #f)
        (is-partial? #f)
        (expanded? #f)
        (show-images? #t)
        (is-error? #f)
        (duration-ms #f)
        (output-pad 1)
      ) ;make-tool-render-context
      tool-render-context?
      (args tool-render-context-args)
      (tool-call-id tool-render-context-tool-call-id)
      (invalidate tool-render-context-invalidate)
      (state tool-render-context-state)
      (cwd tool-render-context-cwd)
      (execution-started? tool-render-context-execution-started?)
      (args-complete? tool-render-context-args-complete?)
      (is-partial? tool-render-context-is-partial?)
      (expanded? tool-render-context-expanded?)
      (show-images? tool-render-context-show-images?)
      (is-error? tool-render-context-is-error?)
      (duration-ms tool-render-context-duration-ms)
      (output-pad tool-render-context-output-pad)
    ) ;define*-record-type

    (define*-record-type <tool-render-result-options>
      (make-tool-render-result-options (expanded? #f) (is-partial? #f))
      tool-render-result-options?
      (expanded? tool-render-result-options-expanded?)
      (is-partial? tool-render-result-options-is-partial?)
    ) ;define*-record-type

    (define*-record-type <extension-theme>
      (make-extension-theme (fg #f))
      extension-theme?
      (fg extension-theme-fg)
    ) ;define*-record-type

    (define*-record-type <extension-component>
      (make-extension-component (render #f)
        (handle-input #f)
        (handle-mouse #f)
        (invalidate #f)
        (cursor-position #f)
      ) ;make-extension-component
      extension-component?
      (render extension-component-render)
      (handle-input extension-component-handle-input)
      (handle-mouse extension-component-handle-mouse)
      (invalidate extension-component-invalidate)
      (cursor-position extension-component-cursor-position)
    ) ;define*-record-type

    (define*-record-type <extension-component-factory>
      (make-extension-component-factory name (source #f) (make #f))
      extension-component-factory?
      (name extension-component-factory-name)
      (source extension-component-factory-source)
      (make extension-component-factory-make)
    ) ;define*-record-type

    (define*-record-type <extension-custom-request>
      (make-extension-custom-request id factory-name (args '()) (reply #f))
      extension-custom-request?
      (id extension-custom-request-id)
      (factory-name extension-custom-request-factory-name)
      (args extension-custom-request-args)
      (reply extension-custom-request-reply)
    ) ;define*-record-type

    (define*-record-type <extension-custom-response>
      (make-extension-custom-response id (value #f))
      extension-custom-response?
      (id extension-custom-response-id)
      (value extension-custom-response-value)
    ) ;define*-record-type

  ) ;begin
) ;define-library
