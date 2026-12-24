;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; /model 命令：选择器交互、精确引用切换、thinking 联动与持久化
;; （对齐上游 handleModelCommand + session.setModel）
(define-library (gfcode app interactive app-model)
  (export pi-app-model-command? pi-app-submit-model! pi-app-apply-model-ui!
    pi-app-model-catalog pi-app-refresh-thinking! pi-app-restore-model!
  ) ;export
  (import (scheme base)
    (scheme char)
    (scheme write)
    (liii go)
    (liii string)
    (liii list)
    (liii path)
    (liii tui)
    (liii pi agent queue)
    (liii pi ai models)
    (only (liii pi ai providers registry) pi-provider-catalog?)
    (liii pi ai thinking)
    (liii pi code config)
    (liii pi code config settings)
    (liii pi code config user-catalog)
    (gfcode app interactive state)
    (gfcode app interactive extension-ui-state)
    (gfcode app interactive render)
    (gfcode app interactive views)
    (gfcode app interactive footer)
    (gfcode app interactive thinking)
    (gfcode app interactive app-thinking)
    (gfcode app interactive app-selection)
    (gfcode app interactive model-selector)
  ) ;import
  (begin

    ;; 重建模型目录快照（纯函数，供 /config 返回后刷新前台选择器与后台 worker 目录）：
    ;; models: 按 models/providers.json 白名单装配并排序的可用模型列表
    ;; default-model: settings.json 显式指定的 defaultProvider/defaultModel 对；
    ;;                未设置或文件缺失时为 #f（不在选择器上错误标记默认模型）
    (define (pi-app-model-catalog . opt-config-dir)
      (let* ((config-dir (if (pair? opt-config-dir) (car opt-config-dir) (gf-get-config-dir))
             ) ;config-dir
             (dir-path (if (string? config-dir) (path config-dir) config-dir))
             (dir-str (if (string? config-dir) config-dir (path->string config-dir)))
             (models-store (pi-build-user-catalog dir-str))
             (models (pi-usable-models models-store))
             (raw-settings (pi-read-json-file (path-join dir-path "settings.json")))
             (p (and (pair? raw-settings) (json-dict-ref raw-settings "defaultProvider" #f)))
             (m (and (pair? raw-settings) (json-dict-ref raw-settings "defaultModel" #f)))
             (default-model
               (if
                 (and (string? p)
                   (not (string-null? (string-trim-both p)))
                   (string? m)
                   (not (string-null? (string-trim-both m)))
                 ) ;and
                 (list (cons 'provider p) (cons 'id m))
                 #f
               ) ;if
             ) ;default-model
            ) ;
        (values models default-model)
      ) ;let*
    ) ;define

    ;; /fast 与 /best 是无参数快捷命令：一次回车即切换到对应的 all-in-one 链，
    ;; 不打开模型选择器。目标链未配置时提示用 gf pi config 配置，保持当前模型。
    (define %model-quick-commands
      (list (cons "/fast" "all-in-one/fast") (cons "/best" "all-in-one/best"))
    ) ;define

    (define (%quick-command-target text)
      (let loop
        ((rest %model-quick-commands))
        (cond ((not (pair? rest)) #f)
              ((equal? (car (car rest)) text) (cdr (car rest)))
              (else (loop (cdr rest)))
        ) ;cond
      ) ;let
    ) ;define

    (define (pi-app-model-command? text)
      (or (string=? text "/model")
        (string-starts? text "/model ")
        (and (%quick-command-target text) #t)
      ) ;or
    ) ;define

    (define (%model-ref model key)
      (let ((k-str (if (symbol? key) (symbol->string key) key))
            (k-sym (if (symbol? key) key (string->symbol key)))
           ) ;
        (or (cdr (or (assoc key model) '(#f . #f)))
          (cdr (or (assoc k-sym model) '(#f . #f)))
          (cdr (or (assoc k-str model) '(#f . #f)))
        ) ;or
      ) ;let
    ) ;define

    ;; 精确引用匹配（对齐上游 findExactModelReferenceMatch）：
    ;; provider/id 复合引用或裸 id，大小写不敏感
    (define (%find-exact-model query models)
      (let ((q (string-downcase (string-trim-both query))))
        (find
          (lambda (model)
            (or (string=? (string-downcase (%model-ref model 'id)) q)
              (string=? (string-append (string-downcase (%model-ref model 'provider))
                          "/"
                          (string-downcase (%model-ref model 'id))
                        ) ;string-append
                q
              ) ;string=?
            ) ;or
          ) ;lambda
          (or models '())
        ) ;find
      ) ;let
    ) ;define

    ;; 记录模型切换状态到会话文件：前台不知道真实会话路径，
    ;; 投递 session_state 任务由后台 worker 惰性解析会话文件后落盘；
    ;; 投递失败只提示警告卡片，不回滚已生效的界面状态。
    ;; 会话文件需与上游 pi 双向兼容，因此：
    ;; - 字段名用上游键名 provider / modelId（不写成本仓库内部的 model-id）
    ;; - all-in-one 伪模型一律不落盘：会话条目里只允许出现真实供应商与模型，
    ;;   伪模型仅存在于本次运行的进程内状态，恢复时由 modelIntent 判定
    (define (%record-model-change! app provider model-id)
      (unless (equal? provider "all-in-one")
        (catch #t
          (lambda ()
            (chan-send! (pi-app-jobs-chan app)
              (list 'session_state
                "model_change"
                (list (cons "provider" provider) (cons "modelId" model-id))
              ) ;list
              1000
            ) ;chan-send!
          ) ;lambda
          (lambda (tag . args)
            (container-add! (%pi-app-chat app)
              (make-tool-card "session" '() 'error "Failed to record model change")
            ) ;container-add!
          ) ;lambda
        ) ;catch
      ) ;unless
    ) ;define

    ;; per-model 覆盖查找（键为 "provider/modelId"）：
    ;; 本实现的 assoc 对字符串键不按 equal? 比较，故自行遍历
    (define (%app-model-thinking-level app provider model-id)
      (let ((wanted (string-append provider "/" model-id))
            (levels (pi-app-model-thinking-levels app))
           ) ;
        (let loop
          ((rest levels))
          (cond ((not (pair? rest)) #f)
                ((not (pair? (car rest))) (loop (cdr rest)))
                ((equal? (car (car rest)) wanted) (cdr (car rest)))
                (else (loop (cdr rest)))
          ) ;cond
        ) ;let
      ) ;let
    ) ;define

    ;; 只更新界面的模型状态（provider/model/supports/可用等级/思考默认级别、
    ;; footer 与编辑器边框）：不持久化默认模型、不写状态条目、不出提示卡片；
    ;; /model 与 /resume 共用，保证显示与实际请求同源
    (define (pi-app-apply-model-ui! app model)
      (let* ((provider (%model-ref model 'provider))
             (model-id (%model-ref model 'id))
             (supports? (and (%model-ref model 'reasoning) #t))
             ;; 目录投影已按显式映射解析；不能因 reasoning 为假而补 off。
             (available (or (%model-ref model 'thinking-levels) '()))
             (requested (or (%app-model-thinking-level app provider model-id)
                          (pi-app-default-thinking-level app)
                          pi-default-thinking-level
                        ) ;or
             ) ;requested
             (new-tl (and (pair? available) (pi-clamp-thinking-level requested available)))
            ) ;
        (%pi-app-provider-set! app provider)
        (%pi-app-model-set! app model-id)
        (%pi-app-supports-thinking?-set! app supports?)
        (%pi-app-available-thinking-levels-set! app available)
        (let ((cw (%model-ref model 'contextWindow)))
          (pi-footer-set-model! (%pi-app-footer app) provider model-id supports? cw)
        ) ;let
        ;; 切模后的等级来自 per-model / 全局默认 / 会话值，不是本次显式覆盖
        (%pi-app-thinking-level-explicit?-set! app #f)
        (pi-app-apply-thinking-level-ui! app new-tl)
      ) ;let*
    ) ;define

    ;; 应用模型切换（对齐上游 setModel）：无论 busy/idle 都立即生效。
    ;; - 状态与 footer 的 provider/model/supports 联动
    ;; - thinking 回退到默认级别并按模型能力收敛（不支持 reasoning 时为 off）
    ;; - persist? 时触发 on-save-model 持久化 settings 默认模型
    ;; - 完成后发布一次完整请求选择快照，Worker 在下次请求前应用
    (define (%apply-model! app model persist?)
      (let* ((old-provider (pi-app-provider app))
             (old-model (pi-app-model app))
             (provider (%model-ref model 'provider))
             (model-id (%model-ref model 'id))
             (model-mode? (or (extension-ui-state-ref (%pi-app-extension-ui app) 'status "plan-mode")
                            (%pi-app-review-active? app)
                          ) ;or
             ) ;model-mode?
             (changed? (not (and (equal? old-provider provider) (equal? old-model model-id)))
             ) ;changed?
            ) ;
        (when model-mode?
          (pi-footer-set-model-override! (%pi-app-footer app) #f #f #f)
        ) ;when
        (pi-app-apply-model-ui! app model)
        (when persist?
          (let ((save (%pi-app-on-save-model app)))
            (when (procedure? save)
              (save provider model-id)
            ) ;when
          ) ;let
        ) ;when
        ;; 仅在模型实际变化时记录一次（Ctrl+S 保存同一模型不写）；
        ;; /model 精确引用、选择器确认与保存默认模型都收敛于此出口
        (when changed?
          (%record-model-change! app provider model-id)
        ) ;when
        (pi-app-publish-request-selection! app model-mode?)
        (%pi-app-active-selector-set! app #f)
        (editor-set-focused! (pi-app-editor app) #t)
        (scroll-view-invalidate! (pi-app-scroll-view app))
        (container-add! (%pi-app-chat app)
          (make-assistant-card (if persist?
                                 (string-append "Default model: " provider "/" model-id)
                                 (string-append "Model: " model-id)
                               ) ;if
          ) ;make-assistant-card
        ) ;container-add!
        (pi-app-render! app)
      ) ;let*
    ) ;define

    (define (%show-model-selector! app initial-search)
      (editor-set-focused! (pi-app-editor app) #f)
      (%pi-app-active-selector-set! app
        (make-model-selector (list (cons 'provider (pi-app-provider app)) (cons 'id (pi-app-model app)))
          (%pi-app-default-model app)
          (pi-app-models app)
          (lambda (model) (%apply-model! app model #f))
          (lambda () (pi-app-close-selector! app))
          (lambda (model) (%apply-model! app model #t))
          initial-search
        ) ;make-model-selector
      ) ;%pi-app-active-selector-set!
      (pi-app-render! app)
    ) ;define

    (define (pi-app-restore-model! app provider model-id)
      (pi-footer-set-model-override! (%pi-app-footer app) #f #f #f)
      (let* ((changed?
               (not (and (equal? provider (pi-app-provider app))
                      (equal? model-id (pi-app-model app))
                    ) ;and
               ) ;not
             ) ;changed?
             (model
               (find
                 (lambda (m)
                   (and (equal? provider (%model-ref m 'provider))
                     (equal? model-id (%model-ref m 'id))
                   ) ;and
                 ) ;lambda
                 (pi-app-models app)
               ) ;find
             ) ;model
            ) ;
        (pi-app-apply-model-ui! app
          (or model (list (cons 'provider provider) (cons 'id model-id)))
        ) ;pi-app-apply-model-ui!
        (when changed?
          (%record-model-change! app provider model-id)
        ) ;when
      ) ;let*
      (%pi-app-thinking-level-explicit?-set! app #f)
      (pi-app-publish-request-selection! app)
      (pi-app-render! app)
    ) ;define

    ;; 重建思考能力后发布请求快照；提取为独立入口避免事件分发器超行数限制。
    (define* (pi-app-refresh-thinking! app models (synced-provider #f) (login? #f))
      (let* ((provider (pi-app-provider app))
             (id (pi-app-model app))
             (current
               (find
                 (lambda (m)
                   (and (equal? provider (%model-ref m 'provider)) (equal? id (%model-ref m 'id)))
                 ) ;lambda
                 models
               ) ;find
             ) ;current
             (target (or synced-provider provider))
             ;; 登录时保留同一供应商下仍可用的选择，否则取该供应商的首个可用模型。
             ;; 普通刷新只允许在尚未选模时初始化目录模型。
             (candidate
               (and
                 (or
                   (and login? synced-provider (not (and current (equal? provider target))))
                   (and (equal? id "") (pi-provider-catalog? target))
                 ) ;or
                 (find (lambda (m) (equal? target (%model-ref m 'provider))) models)
               ) ;and
             ) ;candidate
             (removed? (and (not candidate)
                         (not current)
                         (pi-provider-catalog? provider)
                         (not (equal? id ""))
                       ) ;and
             ) ;removed?
            ) ;
        (when removed?
          (container-add! (%pi-app-chat app)
            (make-assistant-card (string-append provider "/" id
                                   " is no longer available. Use /model to select a model or /login to sync."
                                 ) ;string-append
            ) ;make-assistant-card
          ) ;container-add!
        ) ;when
        (pi-app-apply-model-ui! app
          (or candidate
            current
            (list (cons 'provider provider) (cons 'id (if removed? "" id)))
          ) ;or
        ) ;pi-app-apply-model-ui!
        (when (and login? candidate)
          (%record-model-change! app target (pi-app-model app))
        ) ;when
        (pi-app-publish-request-selection! app)
      ) ;let*
    ) ;define*

    ;; /fast 与 /best 快捷切换：从模型目录精确匹配 all-in-one/<id>，
    ;; 未配置时提示用 gf pi config 配置，保持当前模型，不打开选择器。
    ;; /model：无参数开选择器；精确引用直接切换；否则回退选择器并预填搜索词
    (define (pi-app-submit-model! app text)
      (editor-set-text! (pi-app-editor app) "")
      (let ((quick (%quick-command-target text)))
        (if quick
          (let ((model (%find-exact-model quick (pi-app-models app))))
            (if model
              (%apply-model! app model #f)
              (pi-app-flash! app
                (string-append quick " is not configured. Run gf pi config to configure it.")
              ) ;pi-app-flash!
            ) ;if
          ) ;let
          (let* ((query (string-trim-both (substring text 6)))
                 (model (and (not (string-null? query)) (%find-exact-model query (pi-app-models app)))
                 ) ;model
                ) ;
            (if model (%apply-model! app model #f) (%show-model-selector! app query))
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
