;; pi-app-show-login-oauth!
;; 启动 OAuth 设备码登录：挂占位组件，后台 go worker 跑设备授权与轮询，
;; device_code/done 事件经 pi-app-poll-events! 上屏与落盘（stub 端到端）。
;;
;; 语法
;; ----
;; (pi-app-show-login-oauth! app provider)
;; (pi-app-show-login-oauth! app provider opt-config-dir)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;;
;; provider : string?
;; 服务商 id（kimi-coding）。
;;
;; opt-config-dir : (or string? path?)
;; 可选，配置目录。
;;
;; 返回值
;; ----
;; any
;; 副作用：挂载占位/设备码组件，事件驱动后续流转。

(import (scheme base)
  (liii check)
  (liii os)
  (scheme write)
  (liii go)
  (liii string)
  (liii list)
  (liii path)
  (liii time)
  (liii subprocess)
  (liii tempfile)
  (liii tui)
  (liii tui component)
  (liii tui clipboard)
  (liii tui mouse)
  (liii pi ai auth)
  (liii pi ai config credential)
  (gfcode app interactive state)
  (gfcode app interactive app)
  (gfcode app interactive login-device-code)
  (gfcode app interactive app-login)
) ;import

(check-set-mode! 'report-failed)

(define (parse-port-line line)
  (if (and (string? line) (string-starts? line "PORT:"))
    (string->number (string-trim-both (substring line 5 (string-length line))))
    #f
  ) ;if
) ;define

(define stub-file
  (if (file-exists? "tests/stub_kimi_oauth_server.py")
    "tests/stub_kimi_oauth_server.py"
    (if (file-exists? "../ai/tests/stub_kimi_oauth_server.py")
      "../ai/tests/stub_kimi_oauth_server.py"
      "ai/tests/stub_kimi_oauth_server.py"
    ) ;if
  ) ;if
) ;define

(define (chat-lines app)
  (apply append (map (lambda (c) (component-render c 80)) (pi-app-chat app)))
) ;define

;; 完整链路：占位 → device-code 组件 → Saved 卡片 + 凭据落盘
(let* ((proc (process-spawn (list "python3" stub-file "ok") :stdout 'pipe))
       (port (parse-port-line (process-read-line proc)))
       (host (string-append "http://127.0.0.1:" (number->string port)))
       (tmp (make-temp-dir "gf-oauth-show-" ""))
       (saved-env (getenv "GF_CONFIG_DIR"))
       (saved-host (getenv "KIMI_CODE_OAUTH_HOST"))
       (app (make-pi-app
              :terminal (make-virtual-terminal :width 80 :height 24)
              :handler  (lambda (a m) #t)
              :provider "kimi-coding"
              :model    "k3-256k"
            ) ;make-pi-app
       ) ;app
      ) ;
  (putenv "GF_CONFIG_DIR" tmp)
  (putenv "KIMI_CODE_OAUTH_HOST" host)
  (pi-app-show-login-oauth! app "kimi-coding" tmp)
  ;; 占位组件已挂载；事件必须交给 pi-app-poll-events!，不能直接取走。
  (check-true (component? (pi-app-active-selector app)))
  ;; 轮询事件直至 device-code 组件出现（最多 ~10s）
  (let wait
    ((n 0))
    (when
      (and (< n 100) (not (login-device-code? (pi-app-active-selector app))))
      (pi-app-poll-events! app)
      (sleep 0.1)
      (wait (+ n 1))
    ) ;when
  ) ;let
  (let ((selector (pi-app-active-selector app)))
    (check-true (login-device-code? selector))
    (when (login-device-code? selector)
      (check (login-device-code-user-code selector) => "ABCD-1234")
    ) ;when
  ) ;let
  ;; 继续轮询直至登录完成（授权由 stub 自动完成）
  (let wait
    ((n 0))
    (when (and (< n 100) (pi-app-active-selector app))
      (pi-app-poll-events! app)
      (sleep 0.1)
      (wait (+ n 1))
    ) ;when
  ) ;let
  (check-false (pi-app-active-selector app))
  (check-true (any (lambda (l) (string-contains? l "Saved OAuth credential for kimi-coding"))
                (chat-lines app)
              ) ;any
  ) ;check-true
  (let ((creds (pi-load-auth tmp)))
    (check (length creds) => 1)
    (check (pi-credential-access (car creds)) => "stub-access-token")
    (check (pi-credential-region (car creds)) => host)
  ) ;let
  (if saved-env (putenv "GF_CONFIG_DIR" saved-env) (unsetenv "GF_CONFIG_DIR"))
  (if saved-host
    (putenv "KIMI_CODE_OAUTH_HOST" saved-host)
    (unsetenv "KIMI_CODE_OAUTH_HOST")
  ) ;if
  (process-kill proc)
  (path-unlink (path (path-join tmp "auth.json")))
  (path-rmdir tmp)
) ;let*

;; Esc and replacement invalidate the round before queued notifications are drained.
(with-temp-dir
  (lambda (dir)
    (let ((app (make-pi-app
                 :terminal (make-virtual-terminal :width 80 :height 24)
                 :handler  (lambda args #t)
                 :provider "deepseek"
                 :model    "unchanged"
               ) ;make-pi-app
          ) ;app
         ) ;
      (pi-app-show-login-oauth! app "gfcode-go-cn" dir)
      (let* ((old (pi-app-active-selector app))
             (id (browser-login-state-id (cadr (component-data old))))
            ) ;
        ;; The URL is one logical row even when only its prefix fits on screen.
        (let* ((url (string-append "https://example.test/authorize?state=" (make-string 140 #\x))
               ) ;url
               (vt (pi-app-term app))
               (copied (osc52-copy-sequence url))
              ) ;
          (%login-event! app (list 'browser_login id 'waiting url #f))
          (let-values (((frame cursor) (pi-app-frame-lines app)))
            (let ((row (list-index (lambda (line) (equal? line url)) frame)))
              (check-true (integer? row))
              (when row
                (for-each (lambda (type col)
                            (pi-app-handle-input! app (make-mouse-event type 'left col row #f #f #f))
                          ) ;lambda
                  '(press drag release)
                  '(0 79 79)
                ) ;for-each
                (check-true (and (member copied (virtual-terminal-raw vt)) #t))
              ) ;when
            ) ;let
          ) ;let-values
          (define (copy-count)
            (count (lambda (s) (equal? s copied)) (virtual-terminal-raw vt))
          ) ;define
          (let ((before (copy-count)))
            (pi-app-handle-input! app "c")
            (check (copy-count) => (+ 1 before))
          ) ;let
        ) ;let*
        (component-handle-input old 'escape)
        (check-false (pi-app-active-selector app))
        (pi-app-show-login-oauth! app "gfcode-go-cn" dir)
        (let ((new (pi-app-active-selector app)))
          (%login-event! app (list 'browser_login id 'waiting "unused" #f))
          (%login-event! app (list 'browser_login id 'done #t))
          (check-true (eq? new (pi-app-active-selector app)))
          (check-false
            (equal? id (browser-login-state-id (cadr (component-data new))))
          ) ;check-false
          (component-handle-input new 'escape)
        ) ;let
      ) ;let*
      (check (pi-load-auth dir) => '())
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)
