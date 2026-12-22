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
  (export make-tool-render-context tool-render-context?
    tool-render-context-args tool-render-context-tool-call-id
    tool-render-context-invalidate tool-render-context-state
    tool-render-context-cwd tool-render-context-execution-started?
    tool-render-context-args-complete? tool-render-context-is-partial?
    tool-render-context-expanded? tool-render-context-show-images?
    tool-render-context-is-error? tool-render-context-duration-ms
    tool-render-context-output-pad
    make-tool-render-result-options tool-render-result-options?
    tool-render-result-options-expanded? tool-render-result-options-is-partial?
    make-extension-theme extension-theme? extension-theme-fg
    make-extension-component extension-component? extension-component-render
    extension-component-handle-input extension-component-handle-mouse
    extension-component-invalidate extension-component-cursor-position
    make-extension-component-factory extension-component-factory?
    extension-component-factory-name extension-component-factory-source
    extension-component-factory-make
    make-extension-custom-request extension-custom-request?
    extension-custom-request-id extension-custom-request-factory-name
    extension-custom-request-args extension-custom-request-reply
    make-extension-custom-response extension-custom-response?
    extension-custom-response-id extension-custom-response-value
  ) ;export
  (begin

    ;; 工具渲染上下文：对齐上游 ToolRenderContext，承载调用参数、执行状态与
    ;; 共享状态。state 由宿主按工具调用 ID 维护，render-call 与 render-result
    ;; 共享同一实例。invalidate 通知宿主重绘当前工具行。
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

    ;; 工具结果渲染选项：对齐上游 ToolRenderResultOptions。
    (define*-record-type <tool-render-result-options>
      (make-tool-render-result-options (expanded? #f) (is-partial? #f))
      tool-render-result-options?
      (expanded? tool-render-result-options-expanded?)
      (is-partial? tool-render-result-options-is-partial?)
    ) ;define*-record-type

    ;; 扩展主题：对齐上游 Theme，仅暴露命名配色角色访问，不让插件依赖
    ;; 应用主题常量。fg 是 (role text) -> styled-text 的过程。
    (define*-record-type <extension-theme>
      (make-extension-theme (fg #f))
      extension-theme?
      (fg extension-theme-fg)
    ) ;define*-record-type

    ;; 扩展组件：对齐 (liii tui component) 的契约，但以记录形式跨模块传递，
    ;; 避免插件 import app。render 接收 width 返回行列表；handle-input 接收
    ;; 按键；handle-mouse 接收鼠标事件；invalidate 标记脏区；cursor-position
    ;; 返回 (row col) 供宿主对齐硬件光标（IME 预编辑定位）。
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

    ;; 命名组件工厂：插件加载时在前台会话注册，工具执行经通道只传工厂名与
    ;; 可序列化参数，前台解析工厂后调用 make 构造组件。source 为插件来源
    ;; 标记（如扩展库名），供调试与卸载。
    (define*-record-type <extension-component-factory>
      (make-extension-component-factory name (source #f) (make #f))
      extension-component-factory?
      (name extension-component-factory-name)
      (source extension-component-factory-source)
      (make extension-component-factory-make)
    ) ;define*-record-type

    ;; 通用 custom UI 请求：跨通道消息，仅携带请求 ID、工厂名与可序列化
    ;; 参数。reply 是前台会话内的回答通道，不跨通道传输。
    (define*-record-type <extension-custom-request>
      (make-extension-custom-request id factory-name (args '()) (reply #f))
      extension-custom-request?
      (id extension-custom-request-id)
      (factory-name extension-custom-request-factory-name)
      (args extension-custom-request-args)
      (reply extension-custom-request-reply)
    ) ;define*-record-type

    ;; 通用 custom UI 响应：前台结算后回传结果，按 ID 关联请求。
    (define*-record-type <extension-custom-response>
      (make-extension-custom-response id (value #f))
      extension-custom-response?
      (id extension-custom-response-id)
      (value extension-custom-response-value)
    ) ;define*-record-type

  ) ;begin
) ;define-library
