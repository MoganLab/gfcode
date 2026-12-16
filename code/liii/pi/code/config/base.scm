;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; resolve-pi-config 的 base-cfg 组装段：把已解析的 provider/model/工具/
;; 代理等字段收敛为 <pi-config>，供 config.scm 主流程注入 oauth 钩子。
(define-library (liii pi code config base)
  (import (scheme base)
    (liii pi ai config runtime)
    (liii pi ai config settings)
    (liii pi code core tools)
    (liii pi code core tools parallel)
  ) ;import
  (export pi-make-base-config)
  (begin

    (define (pi-make-base-config agent-dir config-dir provider provider-api
              api-key model-id meta models-store thinking-level
              cli-thinking-explicit? supports-thinking cli-proxy proxy-url tools
              settings headers gfsh? ext-emit
            ) ;pi-make-base-config
      (let ((cfg
              (pi-cfg-set
                (pi-cfg-set (make-pi-config
                              :agent-dir                agent-dir
                              :config-dir               config-dir
                              :provider                 provider
                              :provider-api             provider-api
                              :api-key                  api-key
                              :model-id                 model-id
                              :model-meta               meta
                              :models-store             models-store
                              :thinking-level           thinking-level
                              :thinking-level-explicit? cli-thinking-explicit?
                              :thinking-level-source
                              (if cli-thinking-explicit? 'cli 'default)
                              :supports-thinking supports-thinking
                              :cli-proxy         cli-proxy
                              :proxy-url         proxy-url
                              :tools             tools
                              :tool-execution
                              (if (pi-settings? settings) (pi-settings-tool-execution settings) 'parallel)
                              :tool-resolver        get-tool-definition
                              :execute-tool-call    execute-tool-call
                              :emit-extension-event ext-emit
                              :settings             settings
                            ) ;make-pi-config
                  'headers
                  headers
                ) ;pi-cfg-set
                'gfsh
                gfsh?
              ) ;pi-cfg-set
            ) ;cfg
           ) ;
        (pi-cfg-set cfg 'parallel-runner (pi-make-parallel-runner cfg))
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
