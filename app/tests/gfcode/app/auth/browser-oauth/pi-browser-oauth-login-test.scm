;; pi-browser-oauth-login
;; 绑定真实环回后授权；拒绝无关请求，不向 UI 返回凭证。
;;
;; 语法
;; ----
;; (pi-browser-oauth-login dir notify! cancelled? [open! exchange! save! timeout-ms])
;;
;; 参数
;; ----
;; dir : 配置目录。notify! 接收登录页和是否已打开；cancelled? 检查本轮取消。
;; open!、exchange!、save! 可替换浏览器、换码传输和凭证存储；timeout-ms 为等待上限。
;;
;; 返回值
;; ----
;; 成功返回 #t；取消、拒绝、超时、换码或写盘失败则抛错并释放监听。
(import (liii net)
  (liii time)
  (liii check)
  (liii tempfile)
  (liii path)
  (liii string)
  (liii http)
  (liii uri record)
  (gfcode app auth browser-oauth)
  (liii pi ai config credential)
) ;import
(check-set-mode! 'report-failed)

(define (field url name)
  (let* ((query (cadr (string-split url "?")))
         (pairs (map (lambda (s) (string-split s "=")) (string-split query "&")))
        ) ;
    (uri-decode (cadr (assoc name pairs)))
  ) ;let*
) ;define
(with-temp-dir
  (lambda (dir)
    (path-mkdir (path-join dir "models"))
    (path-write-text (path-join dir "models/gfcode-go-cn.json")
      "{\"baseUrl\":\"https://example.org\"}"
    ) ;path-write-text
    (let ((redirect #f) (exchanged 0) (saved 0) (cancel #f))
      (define (open! url)
        (set! redirect (field url "redirect_uri"))
        (let ((target (string-append redirect "?state=" (field url "state"))))
          (check ((http-get (string-append target "&code=a&code=b")) 'status-code) => 400)
          (check ((http-get (string-append redirect "?state=no&code=a")) 'status-code)
            =>
            400
          ) ;check
          (check ((http-get (string-append target "&code=ok")) 'status-code) => 200)
        ) ;let
        #t
      ) ;define
      (define (exchange! site code uri verifier)
        (check (list site code uri) => (list "https://example.org" "ok" redirect))
        (set! exchanged (+ exchanged 1))
        'credential
      ) ;define
      (define (login save!)
        (pi-browser-oauth-login dir
          (lambda args #t)
          (lambda () cancel)
          open!
          exchange!
          save!
        ) ;pi-browser-oauth-login
      ) ;define
      (check-true
        (login (lambda args (set! saved (+ saved 1)) #t))
      ) ;check-true
      (check-catch 'oauth-save-error (login (lambda args #f)))
      (check-catch 'oauth-denied
        (pi-browser-oauth-login dir
          (lambda args #t)
          (lambda () #f)
          (lambda (url)
            (http-get (string-append (field url "redirect_uri")
                        "?state="
                        (field url "state")
                        "&error=access_denied"
                      ) ;string-append
            ) ;http-get
            #t
          ) ;lambda
          exchange!
          (lambda args (error "unexpected save"))
        ) ;pi-browser-oauth-login
      ) ;check-catch
      (check-catch 'oauth-timeout
        (pi-browser-oauth-login dir
          (lambda args #t)
          (lambda () #f)
          (lambda args #f)
          exchange!
          (lambda args #f)
          1
        ) ;pi-browser-oauth-login
      ) ;check-catch
      ;; Cancel both a blocked accept and a partial HTTP header. The port must
      ;; be closed before the caller regains control, not merely hidden by UI.
      (for-each
        (lambda (partial?)
          (let ((addr #f) (conn #f) (stop? #f))
            (check-catch 'oauth-cancelled
              (pi-browser-oauth-login dir
                (lambda args #t)
                (lambda () stop?)
                (lambda (url)
                  (set! addr (caddr (string-split (field url "redirect_uri") "/")))
                  (when partial?
                    (set! conn (net-dial 'tcp addr))
                    (net-conn-write conn "GET /callback HTTP/1.1\r\nHost: ")
                    (sleep 0.05)
                  ) ;when
                  (set! stop? #t)
                  #t
                ) ;lambda
                exchange!
                (lambda args (error "unexpected save"))
              ) ;pi-browser-oauth-login
            ) ;check-catch
            (when conn
              (net-conn-close conn)
            ) ;when
            (check-catch 'net-error (net-dial 'tcp addr))
          ) ;let
        ) ;lambda
        '(#f #t)
      ) ;for-each
      (set! cancel #t)
      (check-catch 'oauth-cancelled (login (lambda args (error "unexpected save"))))
      (check (list exchanged saved) => '(2 1))
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)
