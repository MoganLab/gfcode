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

    ;; question 扩展：注册 question 工具（对模型暴露名不变），实现位于
    ;; (gfcode question questionnaire)。工具不声明 :default-active?：是否默认
    ;; 启用仍由 config.scm 的 resolve-active-tools 按 TUI 模式决定，避免非交互
    ;; 模式被动加入默认工具集。执行模式保持 'sequential，整批串行避免并发抓占 UI。
    ;; 渲染器由插件自带：调用标题与结果摘要直接经 extension-tool-def 的
    ;; render-call / render-result 字段暴露，宿主经通用 tool-card 渲染读取。

    (define (extension api . opt-context)
      (register-tool! api (questionnaire-definition))
      "question-loaded"
    ) ;define

  ) ;begin
) ;define-library
