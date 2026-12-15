;; pi-auth-login
;; 测试 CLI auth login 子命令与凭证持久化。
;;
;; 语法
;; ----
;; (pi-auth-login provider key)
;; (pi-auth-login provider key config-dir)
;;
;; 参数
;; ----
;; provider : string?
;; 服务商标识名称（如 "deepseek"、"google" 等）。
;;
;; key : string?
;; 服务商 API Key。
;;
;; config-dir : any?
;; 可选，配置目录路径（默认为 (gf-get-config-dir)）。
;;
;; 返回值
;; ----
;; integer?
;; 退出码：成功写入返回 0，失败返回 1。

(import (liii check)
  (liii pi code config model-catalog-sync)
  (liii path)
  (liii string)
  (liii tempfile)
  (liii pi ai auth)
  (gfcode app cli auth)
) ;import

(check-set-mode! 'report-failed)

;; 1. 正确解析并执行 auth login，写入 auth.json
(let* ((tmp (make-temp-dir "gf-auth-cli-" ""))
       (requests '())
       (status
         (parameterize
           ((%deepseek-http
              (lambda (url key)
                (set! requests (cons (list url key) requests))
                (cons 200 "{\"object\":\"list\",\"data\":[]}")
              ) ;lambda
            ) ;%deepseek-http
           ) ;
           (check (pi-auth-login "deepseek" "   " tmp) => 1)
           (check requests => '())
           (run-pi-auth '("login" "--provider" "deepseek" "--key" "sk-cli-123") tmp)
         ) ;parameterize
       ) ;status
       (creds (pi-load-auth tmp))
      ) ;
  (check status => 0)
  (check requests => '(("https://api.deepseek.com/models" "sk-cli-123")))
  (check (length creds) => 1)
  (check (pi-resolve-provider-key "deepseek" creds '()) => "sk-cli-123")

  ;; 2. 支持位置参数格式：gf pi auth login <provider> <key>
  (define gets 0)
  (let ((status2
          (parameterize
            ((%kimi-http (lambda (url key)
                           (check key => "sk-kimi-pos")
                           (set! gets (+ gets 1))
                           (cons 200 "{\"data\":[]}")
                         ) ;lambda
             ) ;%kimi-http
            ) ;
            (run-pi-auth '("login" "kimi-coding" "sk-kimi-pos") tmp)
          ) ;parameterize
        ) ;status2
       ) ;
    (check gets => 1)
    (check status2 => 0)
    (let ((creds2 (pi-load-auth tmp)))
      (check (length creds2) => 2)
      (check (pi-resolve-provider-key "deepseek" creds2 '()) => "sk-cli-123")
      (check (pi-resolve-provider-key "kimi-coding" creds2 '()) => "sk-kimi-pos")
    ) ;let
  ) ;let

  (path-unlink (path (path-join tmp "auth.json")))
  (path-rmdir tmp)
) ;let*

;; 3. qwen-token-plan-cn 登录后用刚保存的 Key 同步一次
(let* ((tmp (make-temp-dir "gf-auth-cli-qwen-" ""))
       (requests '())
       (status
         (parameterize
           ((%qwen-http
              (lambda (url key)
                (set! requests (cons (list url key) requests))
                (cons 200 "{\"object\":\"list\",\"data\":[]}")
              ) ;lambda
            ) ;%qwen-http
           ) ;
           (run-pi-auth '("login" "qwen-token-plan-cn" "sk-qwen-cli") tmp)
         ) ;parameterize
       ) ;status
      ) ;
  (check status => 0)
  (check requests
    =>
    '(("https://token-plan.maas.qianwenaiapi.com/compatible-mode/v1/models"
       "sk-qwen-cli"))
  ) ;check
  (check (pi-resolve-provider-key "qwen-token-plan-cn" (pi-load-auth tmp) '())
    =>
    "sk-qwen-cli"
  ) ;check
  (path-unlink (path (path-join tmp "auth.json")))
  (path-rmdir tmp)
) ;let*

;; 4. minimax-cn（Coding Plan）登录后用刚保存的 Key 同步一次
(let* ((tmp (make-temp-dir "gf-auth-cli-minimax-" ""))
       (requests '())
       (status
         (parameterize
           ((%minimax-http
              (lambda (url key)
                (set! requests (cons (list url key) requests))
                (cons 200 "{\"data\":[],\"has_more\":false}")
              ) ;lambda
            ) ;%minimax-http
           ) ;
           (run-pi-auth '("login" "minimax-cn" "sk-cp-minimax-cli") tmp)
         ) ;parameterize
       ) ;status
      ) ;
  (check status => 0)
  (check requests
    =>
    '(("https://api.minimaxi.com/anthropic/v1/models" "sk-cp-minimax-cli"))
  ) ;check
  (check (pi-resolve-provider-key "minimax-cn" (pi-load-auth tmp) '())
    =>
    "sk-cp-minimax-cli"
  ) ;check
  (path-unlink (path (path-join tmp "auth.json")))
  (path-rmdir tmp)
) ;let*

;; 5. 缺失参数时报错并返回 1
(let* ((tmp (make-temp-dir "gf-auth-cli-" ""))
       (status (run-pi-auth '("login" "--provider" "deepseek") tmp))
      ) ;
  (check status => 1)
  (path-rmdir tmp)
) ;let*

(check-report)
