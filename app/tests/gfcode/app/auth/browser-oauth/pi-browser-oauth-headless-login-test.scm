;; pi-browser-oauth-headless-login
;; 无图形化授权不启动本地回调监听器，只接受手动提交结果。
;;
;; 语法
;; ----
;; (pi-browser-oauth-headless-login dir notify! cancelled? manual-input! invalid!
;;   [exchange! save! timeout-ms sync! on-catalog])
;;
;; 参数
;; ----
;; dir 是配置目录；notify! 接收授权链接；cancelled? 查询取消状态。
;; manual-input! 非阻塞地返回 (receipt code state) 或 #f；invalid! 通知清空重填。
;; exchange!、save!、sync! 可替换换码、存储和同步；timeout-ms 为等待上限。
;;
;; 返回值
;; ----
;; 成功返回 #t；取消、超时、换码或保存失败抛错。授权与换码使用同一轮的动态回调地址。
(import (liii check)
  (liii net)
  (liii tempfile)
  (liii path)
  (liii string)
  (liii uri record)
  (liii pi ai auth oauth authorization-code)
  (gfcode app auth browser-oauth)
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
    (define redirect #f)
    (define challenge #f)
    (define state #f)
    (define attempts 0)
    (define invalid 0)
    (define exchanged 0)
    (define saved 0)
    (define synced 0)
    (define cancelled #f)
    (define (notify! url)
      (set! redirect (field url "redirect_uri"))
      (check-true (string-starts? redirect "http://127.0.0.1:"))
      (check-true (string-ends? redirect "/callback"))
      (let* ((addr (caddr (string-split redirect "/")))
             (port (string->number (cadr (string-split addr ":"))))
            ) ;
        (check-true (and (integer? port) (<= 49152 port 65535)))
        (check-catch 'net-error (net-conn-close (net-dial 'tcp addr)))
      ) ;let*
      (set! challenge (field url "code_challenge"))
      (set! state (field url "state"))
    ) ;define
    (define (exchange! site code uri verifier)
      (check (list site code uri) => (list "https://example.org" "ok" redirect))
      (check-true (equal? challenge (pi-oauth-pkce-challenge verifier)))
      (set! exchanged (+ exchanged 1))
      'credential
    ) ;define
    (define (save! dir site cred)
      (set! saved (+ saved 1))
      #t
    ) ;define
    (define (sync! dir cfg)
      (set! synced (+ synced 1))
      '((failed . #f))
    ) ;define
    (define (manual!)
      (list "" "ok" state)
    ) ;define
    (define* (login poll! (timeout 4000) (exchange exchange!) (save save!))
      (pi-browser-oauth-headless-login dir
        notify!
        (lambda () cancelled)
        poll!
        (lambda () (set! invalid (+ invalid 1)))
        exchange
        save
        timeout
        sync!
      ) ;pi-browser-oauth-headless-login
    ) ;define*
    (path-mkdir (path-join dir "models"))
    (path-write-text (path-join dir "models/gfcode-go-cn.json")
      "{\"baseUrl\":\"https://example.org\"}"
    ) ;path-write-text
    (check-true
      (login
        (lambda ()
          (set! attempts (+ attempts 1))
          (case attempts
           ((1) (list "" "ok" "wrong"))
           ((2) (list "gf1.bad" "ok" state))
           (else (manual!))
          ) ;case
        ) ;lambda
      ) ;login
    ) ;check-true
    (check (list invalid exchanged saved synced) => '(2 1 1 1))
    (let ((previous state))
      (check-true (login manual!))
      (check-false (equal? state previous))
    ) ;let
    (check (list exchanged saved synced) => '(2 2 2))
    (check-catch 'oauth-save-error (login manual! 4000 exchange! (lambda args #f)))
    (check-catch 'oauth-timeout (login (lambda () #f) 300))
    (check-catch 'oauth-cancelled (login (lambda () (set! cancelled #t) #f)))
    (set! cancelled #f)
    (check-catch 'oauth-cancelled
      (login manual! 4000 (lambda args (set! cancelled #t) 'late-credential))
    ) ;check-catch
    (check (list exchanged saved synced) => '(3 2 2))
  ) ;lambda
) ;with-temp-dir

(check-report)
