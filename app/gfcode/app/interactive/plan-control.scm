;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License

;; Plan 模式状态栏的前台同步辅助：生成期间前台把 /plan、/plan --auto 的
;; 控制指令成功投递到 plan-control-chan 后，立即把目标模式写入状态栏；
;; 后台下发的 plan-mode 状态到达时回显同模式或表示阶段转换，据此保护用户
;; 最新选择，避免后台旧状态回退前台刚切换的显示。
(define-library (gfcode app interactive plan-control)
  (export pi-app-plan-control-switch! pi-app-plan-sync-from-backend!
    %plan-mode-hint-manual %plan-mode-hint-auto %plan-mode-status-auto
    %plan-mode-status-manual
  ) ;export
  (import (scheme base)
    (liii string)
    (gfcode app interactive state)
    (gfcode app interactive extension-ui-state)
    (gfcode app interactive views theme)
  ) ;import
  (begin

    (define %mode-hint-sep " · ")
    (define %plan-quit-hint " · /plan --quit: exit plan mode")
    (define %plan-mode-hint-manual
      " · /plan --auto: plan and run without questions or approval"
    ) ;define
    (define %plan-mode-hint-auto " · /plan: switch to plan mode (Q&A + approval)")

    (define %plan-mode-status-auto
      (string-append "📝 plan --auto" %plan-mode-hint-auto %plan-quit-hint)
    ) ;define

    (define %plan-mode-status-manual
      (string-append "📝 plan" %plan-mode-hint-manual %plan-quit-hint)
    ) ;define

    (define (plan-status-text mode)
      (if (eq? mode 'auto) %plan-mode-status-auto %plan-mode-status-manual)
    ) ;define

    (define (%dim-suffix text)
      (let ((idx (string-position %mode-hint-sep text)))
        (if (not idx)
          text
          (string-append (substring text 0 idx)
            %fg-dim
            (substring text idx (string-length text))
            %ansi-reset
          ) ;string-append
        ) ;if
      ) ;let
    ) ;define

    (define (store-plan-mode! app text)
      (let ((ui (%pi-app-extension-ui app)))
        (if text
          (extension-ui-state-set! ui 'status "plan-mode" (%dim-suffix text))
          (extension-ui-state-remove! ui 'status "plan-mode")
        ) ;if
      ) ;let
    ) ;define

    ;; 控制指令投递成功后立即记录目标模式并写入状态栏。
    ;; 与 lifecycle 的状态栏文案保持一致；后台最终在检查点应用工具集与提示词，
    ;; 此处只更新前台显示，不中断生成、不执行已有计划。
    (define (pi-app-plan-control-switch! app auto?)
      (let ((mode (if auto? 'auto 'manual)))
        (%pi-app-plan-user-mode-set! app mode)
        (store-plan-mode! app (plan-status-text mode))
      ) ;let
    ) ;define

    ;; 后台下发的 plan-mode 状态：规划态文案回显同模式时保持显示；
    ;; 与前台最新选择相反时不回退（旧事件防回跳）；#f 或执行进度文案表示
    ;; 阶段转换，清除前台模式并交还后台文案。
    (define (pi-app-plan-sync-from-backend! app value)
      (cond
       ((not (and (string? value) (string-starts? (string-trim-both value) "📝")))
        (%pi-app-plan-user-mode-set! app #f)
        (store-plan-mode! app value)
       ) ;
       (else
         (let ((auto? (string-starts? (string-trim-both value) "📝 plan --auto"))
               (user-mode (%pi-app-plan-user-mode app))
              ) ;
           (cond ((not user-mode) (store-plan-mode! app value))
                 ((eq? user-mode 'auto)
                  (store-plan-mode! app (if auto? value %plan-mode-status-auto))
                 ) ;
                 (else (store-plan-mode! app (if auto? %plan-mode-status-manual value)))
           ) ;cond
         ) ;let
       ) ;else
      ) ;cond
    ) ;define

  ) ;begin
) ;define-library
