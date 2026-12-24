;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; TUI 启动信息提取：页脚显示与 make-pi-app 初始化共用的配置解析
(define-library (gfcode app cli tui)
  (export pi-tui-footer-info)
  (import (scheme base)
    (scheme process-context)
    (liii pi code cli args)
    (liii pi code config)
    (liii pi code session-state)
    (only (liii pi ai models defaults) PI_DEFAULT_PROVIDER)
    (liii pi ai models)
    (liii pi ai config settings)
    (liii pi ai config model-metadata)
    (gfcode app cli startup-profile)
  ) ;import
  (begin

    (define (%pi-tui-context-window cfg)
      (let ((meta (pi-cfg-ref cfg 'model-meta)))
        (if (pi-model-metadata? meta) (pi-model-metadata-context-window meta) #f)
      ) ;let
    ) ;define

    (define (%pi-tui-footer-fields cfg)
      (let* ((provider (pi-cfg-ref cfg 'provider PI_DEFAULT_PROVIDER))
             (model-id (pi-cfg-ref cfg 'model-id (or (pi-provider-default-model provider) ""))
             ) ;model-id
             (tl (pi-cfg-ref cfg 'thinking-level "off"))
             (supports (pi-cfg-ref cfg 'supports-thinking #t))
             (settings (pi-cfg-ref cfg 'settings))
             (default-tl (if settings (pi-settings-default-thinking-level settings) #f))
             (model-thinking-levels (if settings (pi-settings-model-thinking-levels settings) '())
             ) ;model-thinking-levels
             (config-dir (pi-cfg-config-dir cfg))
             (models-store (pi-cfg-ref cfg 'models-store '()))
             (models (pi-usable-models models-store))
             (default-model
               (and settings
                 (pi-settings-default-model settings)
                 (list (cons 'provider (pi-settings-default-provider settings))
                   (cons 'id (pi-settings-default-model settings))
                 ) ;list
               ) ;and
             ) ;default-model
             (context-window (%pi-tui-context-window cfg))
            ) ;
        (list provider
          model-id
          tl
          (and supports #t)
          default-tl
          config-dir
          models
          default-model
          (and settings (pi-settings-hide-thinking-block settings) #t)
          model-thinking-levels
          context-window
          (if settings (pi-settings-enable-skill-commands settings) #t)
          (and (pi-cfg-ref cfg 'thinking-level-explicit?) #t)
          (pi-model-available-thinking-levels models-store provider model-id)
        ) ;list
      ) ;let*
    ) ;define

    (define (pi-tui-footer-info parsed)
      (pi-startup-phase "footer-info"
        (lambda ()
          (catch #t
            (lambda ()
              (let* ((cfg (resolve-pi-config parsed (get-environment-variables) :tui? #t))
                     (session-state (pi-load-session-state parsed cfg))
                    ) ;
                (let-values (((cfg _warnings) (pi-resolve-session-state cfg session-state parsed)))
                  (%pi-tui-footer-fields cfg)
                ) ;let-values
              ) ;let*
            ) ;lambda
            (lambda args
              (let ((provider (or (pi-args-ref parsed 'provider) PI_DEFAULT_PROVIDER)))
                (list provider
                  (or (pi-args-ref parsed 'model) (pi-provider-default-model provider) "")
                  (or (pi-args-ref parsed 'thinking-level) "medium")
                  #t
                  #f
                  (gf-get-config-dir)
                  '()
                  #f
                  #f
                  '()
                  #f
                  #t
                  (and (string? (pi-args-ref parsed 'thinking-level))
                    (not (string-null? (string-trim-both (pi-args-ref parsed 'thinking-level))))
                  ) ;and
                  '()
                ) ;list
              ) ;let
            ) ;lambda
          ) ;catch
        ) ;lambda
      ) ;pi-startup-phase
    ) ;define
  ) ;begin
) ;define-library
