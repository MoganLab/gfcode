;; app-resume-state-test
;; 恢复会话状态时按模型映射验证思考档位。
;;
;; 语法
;; ----
;; pi-app-handle-resume-event! app event
;;
;; 参数
;; ----
;; app : pi-app? 应用实例。
;; event : list? 恢复事件，携带会话模型与思考等级。
;;
;; 返回值
;; ----
;; 更新界面会话状态；未映射的等级不能覆盖当前模型的可用档位。

(import (scheme base)
  (liii check)
  (liii go)
  (liii path)
  (liii shutil)
  (liii string)
  (liii uuid)
  (liii tui)
  (liii pi ai message)
  (liii pi code cli args)
  (liii pi code config)
  (liii pi code core session-manager)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive app-resume)
  (gfcode app interactive worker)
  (gfcode app interactive worker-model)
) ;import

(check-set-mode! 'report-failed)

(define model
  '((provider . "acme")
    (id . "big")
    (reasoning . #t)
    (thinking-levels "low" "high"))
) ;define

(define app
  (make-pi-app
    :terminal                  (make-virtual-terminal :width 100 :height 40)
    :provider                  "old"
    :model                     "old-model"
    :thinking-level            "low"
    :supports-thinking         #t
    :default-thinking-level    "medium"
    :available-thinking-levels '("low" "high")
    :models                    (list model)
  ) ;make-pi-app
) ;define
(pi-app-handle-resume-event! app
  '(session_resumed "/tmp/a"
     "saved"
     ((thinkingLevel . "high") (model (provider . "acme") (modelId . "big"))))
) ;pi-app-handle-resume-event!
(check (pi-app-thinking-level app) => "high")
(pi-app-handle-resume-event! app
  '(session_resumed "/tmp/b"
     "saved"
     ((thinkingLevel . "max") (model (provider . "acme") (modelId . "big"))))
) ;pi-app-handle-resume-event!
(check (pi-app-thinking-level app) => "high")
(check (pi-app-thinking-level-explicit? app) => #f)

;; /resume 后未发普通消息直接 /compact：选择快照已发布，compact 使用恢复后的模型配置
(let* ((tmp-dir (path->string (path-join (path-temp-dir) (uuid4))))
       (file (path->string (path-join tmp-dir (path "session.jsonl"))))
       (sel-chan (make-chan 16))
       (events (make-chan 32))
       (seen-cfgs '())
      ) ;
  (path-mkdir tmp-dir :parents #t :exist-ok #t)
  (path-write-text (path-join tmp-dir (path "settings.json"))
    "{\"compaction\":{\"enabled\":true,\"reserveTokens\":0,\"keepRecentTokens\":10}}"
  ) ;path-write-text
  (path-write-text (path-join tmp-dir (path "auth.json"))
    "{\"google\":{\"type\":\"api_key\",\"key\":\"fixture-key\"}}"
  ) ;path-write-text
  (save-session-header! file "compact-resume" "2026-12-17T00:00:00.000Z" tmp-dir)
  (persist-new-messages! file
    '()
    (list (pi-user-message (string-append "old-history " (make-string 400 #\o)))
      (pi-assistant-message (list (pi-text-block "old-answer")))
      (pi-user-message (string-append "recent-question " (make-string 400 #\r)))
      (pi-assistant-message (list (pi-text-block "recent-answer")))
    ) ;list
  ) ;persist-new-messages!
  (let* ((compact-model (list (cons 'provider "google")
                          (cons 'id "gemini-2.5-pro")
                          (cons 'reasoning #t)
                          (cons 'thinking-levels '("low" "high"))
                        ) ;list
         ) ;compact-model
         (compact-app (make-pi-app
                        :terminal (make-virtual-terminal :width 100 :height 40)
                        :provider "google"
                        :model    "gemini-2.5-pro"
                        :thinking-level            "low"
                        :supports-thinking         #t
                        :available-thinking-levels '("low" "high")
                        :models                    (list compact-model)
                      ) ;make-pi-app
         ) ;compact-app
         (parsed (parse-pi-args '("--model" "google/gemini-2.5-flash")))
         (base-cfg
           (pi-cfg-set
             (pi-cfg-set (resolve-pi-config parsed (list (cons "PI_CODING_AGENT_DIR" tmp-dir)))
               'config-dir
               tmp-dir
             ) ;pi-cfg-set
             'request-fn
             (lambda (provider cfg . rest)
               (set! seen-cfgs (cons cfg seen-cfgs))
               (pi-assistant-message (list (pi-text-block "digest")))
             ) ;lambda
           ) ;pi-cfg-set
         ) ;base-cfg
         (eff-box (pi-make-effective-cfg-box base-cfg))
        ) ;
    (pi-app-handle-resume-event! compact-app
      '(session_resumed "/tmp/compact-resume.jsonl"
         "saved"
         ((thinkingLevel . "high")
          (model (provider . "google") (modelId . "gemini-2.5-pro"))))
    ) ;pi-app-handle-resume-event!
    (let ((snap (chan-try-recv! (pi-app-request-selection-chan compact-app) #f)))
      (check (and (pair? snap) (car snap)) => "google")
      (check (cadr snap) => "gemini-2.5-pro")
      (check (caddr snap) => "high")
      (chan-send! sel-chan snap 1000)
    ) ;let
    (let ((compact-cfg
            (append base-cfg
              (list
                (cons 'request-fn
                  (lambda (provider cfg . rest)
                    (set! seen-cfgs (cons cfg seen-cfgs))
                    (pi-assistant-message (list (pi-text-block "digest")))
                  ) ;lambda
                ) ;cons
              ) ;list
            ) ;append
          ) ;compact-cfg
         ) ;
      (pi-worker-handle-job '(compact)
        parsed
        compact-cfg
        (vector file)
        events
        #f
        #f
        #f
        eff-box
        sel-chan
      ) ;pi-worker-handle-job
    ) ;let
    (check-true (pair? seen-cfgs))
    (when (pair? seen-cfgs)
      (check (pi-cfg-ref (car seen-cfgs) 'provider) => "google")
      (check (pi-cfg-ref (car seen-cfgs) 'model-id) => "gemini-2.5-pro")
      (check (pi-cfg-ref (car seen-cfgs) 'thinking-level) => "high")
    ) ;when
  ) ;let*
  (rmtree tmp-dir)
) ;let*

(check-report)
