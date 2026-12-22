;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi code core extensions)
  (import (scheme base)
    (liii pi code core extensions types)
    (liii pi code core extensions registry)
    (liii pi code core extensions event)
    (liii pi code core extensions discovery)
    (liii pi code core extensions loader)
    (liii pi code core extension-notify)
  ) ;import
  (export
    ;; ExtensionRegistry
    make-extension-registry
    extension-registry?
    extension-registry-tools
    extension-registry-flags
    extension-registry-commands
    extension-registry-listeners
    extension-registry-flows
    extension-registry-validators
    extension-registry-augmenters
    extension-registry-prompt-injectors
    set-extension-registry-tools!
    set-extension-registry-flags!
    set-extension-registry-commands!
    set-extension-registry-listeners!
    set-extension-registry-flows!
    set-extension-registry-validators!
    set-extension-registry-augmenters!
    set-extension-registry-prompt-injectors!
    extension-registry-get-listeners

    ;; ExtensionAPI
    make-extension-api
    extension-api?
    extension-api-registry

    ;; ExtensionContext
    make-extension-context
    extension-context?
    extension-context-session-id
    extension-context-cwd
    extension-context-model
    extension-context-registry
    extension-context-extra
    extension-context-notify
    extension-context-has-ui

    ;; ExtensionToolDef
    make-extension-tool-def
    extension-tool-def?
    extension-tool-def-name
    extension-tool-def-description
    extension-tool-def-parameters
    extension-tool-def-execute
    extension-tool-def-snippet
    extension-tool-def-guidelines
    extension-tool-def-default-active?
    extension-tool-def-execution-mode
    extension-tool-def-render-call
    extension-tool-def-render-result

    ;; Tool Render & Component Protocol
    make-tool-render-context
    tool-render-context?
    tool-render-context-args
    tool-render-context-tool-call-id
    tool-render-context-invalidate
    tool-render-context-state
    tool-render-context-cwd
    tool-render-context-execution-started?
    tool-render-context-args-complete?
    tool-render-context-is-partial?
    tool-render-context-expanded?
    tool-render-context-show-images?
    tool-render-context-is-error?
    tool-render-context-duration-ms
    tool-render-context-output-pad
    make-tool-render-result-options
    tool-render-result-options?
    tool-render-result-options-expanded?
    tool-render-result-options-is-partial?
    make-extension-theme
    extension-theme?
    extension-theme-fg
    make-extension-component
    extension-component?
    extension-component-render
    extension-component-handle-input
    extension-component-handle-mouse
    extension-component-invalidate
    extension-component-cursor-position
    make-extension-component-factory
    extension-component-factory?
    extension-component-factory-name
    extension-component-factory-source
    extension-component-factory-make
    make-extension-custom-request
    extension-custom-request?
    extension-custom-request-id
    extension-custom-request-factory-name
    extension-custom-request-args
    extension-custom-request-reply
    make-extension-custom-response
    extension-custom-response?
    extension-custom-response-id
    extension-custom-response-value

    ;; ExtensionFlagDef
    make-extension-flag-def
    extension-flag-def?
    extension-flag-def-flag
    extension-flag-def-description
    extension-flag-def-handler
    extension-flag-def-type
    extension-flag-def-default
    extension-flag-def-key
    extension-flag-def-aliases
    extension-flag-def-takes-arg?
    extension-flag-def-validator

    ;; ExtensionCommandDef
    make-extension-command-def
    extension-command-def?
    extension-command-def-name
    extension-command-def-description
    extension-command-def-handler
    extension-command-def-params

    ;; ExtensionFlowDef
    make-extension-flow-def
    extension-flow-def?
    extension-flow-def-name
    extension-flow-def-predicate
    extension-flow-def-handler
    extension-flow-def-local?
    extension-flow-def-priority

    ;; Registry Operations
    target->registry
    default-extension-registry
    set-default-extension-registry!

    register-tool!
    extension-register-tool!
    find-extension-tool
    extension-registry-tools-list
    extension-registry-default-tool-names

    register-flag!
    extension-register-flag!
    find-extension-flag
    extension-registry-flags-list

    register-command!
    extension-register-command!
    find-extension-command
    extension-registry-commands-list

    register-flow!
    extension-register-flow!
    find-extension-flow
    extension-registry-flows-list

    register-validator!
    extension-register-validator!
    extension-registry-validators-list

    register-config-augmenter!
    extension-registry-augmenters-list

    register-prompt-injector!
    extension-register-prompt-injector!
    extension-registry-prompt-injectors-list
    extension-registry-collect-prompt-injectors

    current-extension-registry
    set-current-extension-registry!
    with-extension-registry

    ;; Event Lifecycle
    pi-on!
    pi-emit!

    ;; Extension Notify（会话级注入点；仿 ai/abort.scm）
    pi-extension-notify-set!
    pi-extension-notify-reset!
    pi-extension-notify?
    pi-extension-notify

    ;; Discovery & Loader
    pi-scan-extension-dir
    pi-discover-extensions
    pi-default-builtin-extensions-dir
    pi-disable-guard!
    pi-guard-disabled?
    pi-load-extension
    pi-load-extensions
    pi-load-results-success-count
    pi-load-results-failed-count
  ) ;export
  (begin
  ) ;begin
) ;define-library
