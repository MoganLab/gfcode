;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi ai tools definition)
  (import (scheme base) (liii base))
  (export pi-tool-definition pi-tool-definition? pi-tool-definition-name
    pi-tool-definition-description pi-tool-definition-parameters
    pi-tool-definition-execute pi-tool-definition-snippet
    pi-tool-definition-guidelines pi-tool-definition-execution-mode
  ) ;export
  (begin

    (define*-record-type <pi-tool-definition>
      (pi-tool-definition name
        description
        parameters
        execute
        (snippet "")
        (guidelines '())
        ;; 工具级执行模式覆盖：'sequential 使所在批次整批串行；#f 跟随全局配置
        (execution-mode #f)
      ) ;pi-tool-definition
      pi-tool-definition?
      (name pi-tool-definition-name)
      (description pi-tool-definition-description)
      (parameters pi-tool-definition-parameters)
      (execute pi-tool-definition-execute)
      (snippet pi-tool-definition-snippet)
      (guidelines pi-tool-definition-guidelines)
      (execution-mode pi-tool-definition-execution-mode)
    ) ;define*-record-type

  ) ;begin
) ;define-library
