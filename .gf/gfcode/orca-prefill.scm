;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License.
;;
;;
;; Orca prefill 扩展：会话启动时把 Orca 预填文本注入编辑器，让 worker 在 Orca
;; 面板首次 ready 后即可携带初始输入。
;;
;; 仅在检测到 Orca 面板环境（ORCA_PANE_KEY）时激活；非 Orca 环境保持原有行为。
;; 预填文本取自环境变量 ORCA_PI_PREFILL，读取后立即从进程环境中删除，避免
;; 会话重载（reload）时重复注入。注入通过扩展上下文 extra 中的 ui 回调
;; set-editor-text 实现，对应 app 侧 handle-extension-ui! 的 set-editor-text 分支，
;; 最终调用 editor-set-text! 设置 TUI 编辑器文本。
;;
;; 注入失败（无 ui 回调、回调抛错、文本为空）只记录日志，绝不抛出，保证不拖垮
;; agent 主循环。由于 gfcode 扩展事件未暴露 session_start 的 reason 字段，本扩展
;; 仅在首次 session_start 注入一次（与删除环境变量的语义等价），不区分
;; startup/reload/new/resume。

(define-library (gfcode orca-prefill)
  (import (scheme base)
    (scheme char)
    (scheme process-context)
    (liii string)
    (liii os)
    (liii pi code core extensions)
    (liii pi ai log)
  ) ;import
  (export extension orca-prefill-text orca-inject!)
  (begin

    (define %injected? #f)

    (define (%env name)
      (let ((v (get-environment-variable name)))
        (and (string? v) (not (string-null? (string-trim-both v))) v)
      ) ;let
    ) ;define

    (define (orca-prefill-text)
      (%env "ORCA_PI_PREFILL")
    ) ;define

    (define (%ui-callback ctx)
      (let* ((extra (and ctx (extension-context-extra ctx)))
             (entry (and (list? extra) (assq 'ui extra)))
            ) ;
        (and entry (procedure? (cdr entry)) (cdr entry))
      ) ;let*
    ) ;define

    (define (orca-inject! ctx text)
      (let ((ui (%ui-callback ctx)))
        (and ui
          (string? text)
          (not (string-null? (string-trim-both text)))
          (catch #t
            (lambda () (ui 'set-editor-text text) #t)
            (lambda (key . args)
              (pi-log-error! (string-append "orca-prefill inject failed error="
                               (object->string key)
                               ": "
                               (object->string args)
                             ) ;string-append
              ) ;pi-log-error!
              #f
            ) ;lambda
          ) ;catch
        ) ;and
      ) ;let
    ) ;define

    (define (extension api . opt-context)
      (when (%env "ORCA_PANE_KEY")
        (pi-on! api
          'session_start
          (lambda (payload ctx)
            (unless %injected?
              (set! %injected? #t)
              (let ((text (orca-prefill-text)))
                (when text
                  (unsetenv "ORCA_PI_PREFILL")
                  (orca-inject! ctx text)
                ) ;when
              ) ;let
            ) ;unless
          ) ;lambda
        ) ;pi-on!
      ) ;when
      "orca-prefill-loaded"
    ) ;define

  ) ;begin
) ;define-library
