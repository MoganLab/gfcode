;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License.
;;
;;
;; Orca titlebar 扩展：根据会话生命周期事件更新终端标题，让 Orca 面板能从
;; 标题观察到 working/idle 状态。
;;
;; 标题格式与 Orca 管理的 TypeScript Pi 扩展（orca-titlebar-spinner.ts）保持一致：
;;   闲置：π - <session> - <cwd>
;;   工作：⠋ - <session> - <cwd>
;; 其中 <session> 取自会话文件名（去掉 .jsonl 后缀），<cwd> 取当前工作目录名。
;;
;; 仅在检测到 Orca 面板环境（ORCA_PANE_KEY）时激活；非 Orca 环境保持原有行为，
;; 不修改终端标题。标题通过 ANSI OSC 序列 \x1b]2;<title>\x07 写到 stdout，
;; 写入失败只记录日志，绝不抛出，保证不拖垮 agent 主循环。
;;
;; 由于 gfcode 的扩展事件未暴露 ui_prompt_start/ui_prompt_end，且 Scheme 侧无轻量
;; 定时器，本扩展只做静态状态标题（无逐帧动画、无 needs-input 标记）；
;; 需要逐帧动画与 needs-input 标记的部分由 Orca 侧的标题扩展负责，此为已记录边界。

(define-library (gfcode orca-titlebar)
  (import (scheme base)
    (scheme char)
    (scheme process-context)
    (liii string)
    (liii path)
    (liii os)
    (liii pi code core extensions)
    (liii pi ai log)
  ) ;import
  (export extension orca-title-text orca-write-title!)
  (begin

    (define %working? #f)

    (define (%env name)
      (let ((v (get-environment-variable name)))
        (and (string? v) (not (string-null? (string-trim-both v))) v)
      ) ;let
    ) ;define

    (define (%session-name ctx)
      (let ((sid (and ctx (extension-context-session-id ctx))))
        (if (string? sid)
          (let ((base (path-name (path sid))))
            (if (string-ends? base ".jsonl")
              (substring base 0 (- (string-length base) 5))
              (if (string-null? base) sid base)
            ) ;if
          ) ;let
          #f
        ) ;if
      ) ;let
    ) ;define

    (define (%cwd-basename)
      (let* ((cwd (getcwd)) (p (path cwd)) (name (path-name p)))
        (if (string-null? name) cwd name)
      ) ;let*
    ) ;define

    (define (orca-title-text ctx working?)
      (let ((session (%session-name ctx))
            (cwd (%cwd-basename))
            (marker (if working? "⠋" "-"))
           ) ;
        (if (and (string? session) (not (string-null? session)))
          (string-append "π " marker " " session " - " cwd)
          (string-append "π " marker " " cwd)
        ) ;if
      ) ;let
    ) ;define

    (define (orca-write-title! title)
      (catch #t
        (lambda ()
          (display (string-append "\x1b;]2;" title "\a"))
          (flush-output-port (current-output-port))
        ) ;lambda
        (lambda (key . args)
          (pi-log-error! (string-append "orca-titlebar write failed error="
                           (object->string key)
                           ": "
                           (object->string args)
                         ) ;string-append
          ) ;pi-log-error!
        ) ;lambda
      ) ;catch
    ) ;define

    (define (%paint ctx)
      (orca-write-title! (orca-title-text ctx %working?))
    ) ;define

    (define (extension api . opt-context)
      (when (%env "ORCA_PANE_KEY")
        (pi-on! api
          'session_start
          (lambda (payload ctx) (set! %working? #f) (%paint ctx))
        ) ;pi-on!
        (pi-on! api
          'agent_start
          (lambda (payload ctx) (set! %working? #t) (%paint ctx))
        ) ;pi-on!
        (pi-on! api
          'agent_end
          (lambda (payload ctx)
            (let ((will-continue (let ((p (assq 'willContinue payload))) (and p (cdr p)))))
              (unless will-continue
                (set! %working? #f)
                (%paint ctx)
              ) ;unless
            ) ;let
          ) ;lambda
        ) ;pi-on!
        (pi-on! api
          'agent_settled
          (lambda (payload ctx) (set! %working? #f) (%paint ctx))
        ) ;pi-on!
      ) ;when
      "orca-titlebar-loaded"
    ) ;define

  ) ;begin
) ;define-library
