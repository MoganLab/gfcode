;; pi-browser-oauth-headless-login
;; 无图形化授权只展示链接，手动输入和自动回调竞争本轮唯一一次换码。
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
;; 成功返回 #t；取消、超时、换码或保存失败抛错，所有退出路径释放监听器。
(import (liii net)
  (liii time)
  (liii check)
  (liii tempfile)
  (liii path)
  (liii string)
  (liii http)
  (liii uri record)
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
    (define state #f)
    (define attempts 0)
    (define invalid 0)
    (define exchanged 0)
    (define saved 0)
    (define synced 0)
    (define cancelled #f)
    (define (notify! url)
      (set! redirect (field url "redirect_uri"))
      (set! state (field url "state"))
    ) ;define
    (define (closed!)
      (check-catch 'net-error (net-dial 'tcp (caddr (string-split redirect "/"))))
    ) ;define
    (define (exchange! site code uri verifier)
      (check (list site code uri) => (list "https://example.org" "ok" redirect))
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
    (define (callback!)
      (http-get (string-append redirect "?state=" state "&code=ok") :timeout 2)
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
    (closed!)
    ;; 即使同一次轮询内两个来源均返回，也只能换码一次。
    (check-true (login (lambda () (callback!) (manual!))))
    (check (list exchanged saved synced) => '(2 2 2))
    (closed!)
    (set! attempts 0)
    (check-true
      (login (lambda ()
               (when (zero? attempts)
                 (callback!)
               ) ;when
               (set! attempts (+ attempts 1))
               #f
             ) ;lambda
      ) ;login
    ) ;check-true
    (check (list exchanged saved synced) => '(3 3 3))
    (closed!)
    (check-catch 'oauth-save-error (login manual! 4000 exchange! (lambda args #f)))
    (closed!)
    (check-catch 'oauth-timeout (login (lambda () #f) 300))
    (closed!)
    (check-catch 'oauth-cancelled (login (lambda () (set! cancelled #t) #f)))
    (closed!)
    (set! cancelled #f)
    (check-catch 'oauth-cancelled
      (login manual! 4000 (lambda args (set! cancelled #t) 'late-credential))
    ) ;check-catch
    (closed!)
    (check (list exchanged saved synced) => '(4 3 3))
  ) ;lambda
) ;with-temp-dir

(check-report)
