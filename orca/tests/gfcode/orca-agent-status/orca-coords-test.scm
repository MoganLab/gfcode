;; orca-coords
;; 解析 Orca agent hook 坐标（端口/令牌/env/version）。endpoint 文件优先于
;; 进程环境变量 alist，缺少端口或令牌时返回 #f。
;;
;; 语法
;; ----
;; (orca-coords endpoint-path env-alist)
;;
;; 参数
;; ----
;; endpoint-path : (or #f string?)
;; 指向 KEY=VALUE 环境文件的路径，#f 表示只用进程环境变量。
;;
;; env-alist : list?
;; 进程环境变量后备 alist，键为 ORCA_AGENT_HOOK_PORT/TOKEN/ENV/VERSION。
;;
;; 返回值
;; ----
;; (or #f list?)
;; 命中返回 ((port . p) (token . t) (env . e) (version . v))，缺失返回 #f。

(import (scheme base)
  (scheme process-context)
  (liii check)
  (liii list)
  (liii path)
  (liii string)
  (liii os)
  (liii pi ai time)
  (gfcode orca-agent-status)
) ;import

(check-set-mode! 'report-failed)

(define (env-coords-list)
  (list (cons "ORCA_AGENT_HOOK_PORT" "9090")
    (cons "ORCA_AGENT_HOOK_TOKEN" "secret")
    (cons "ORCA_AGENT_HOOK_ENV" "staging")
    (cons "ORCA_AGENT_HOOK_VERSION" "v1")
  ) ;list
) ;define

(define (write-line! port text)
  (display text port)
  (newline port)
) ;define

(define (write-endpoint-file path)
  (call-with-output-file path
    (lambda (port)
      (write-line! port "ORCA_AGENT_HOOK_PORT=7070")
      (write-line! port "set ORCA_AGENT_HOOK_TOKEN=tok-from-file")
      (write-line! port "# a comment line")
      (write-line! port "ORCA_AGENT_HOOK_ENV=prod")
    ) ;lambda
  ) ;call-with-output-file
) ;define

(define (tmp-dir-for prefix)
  (path->string
    (path-resolve (string-append prefix (number->string (pi-current-monotonic-millis)))
    ) ;path-resolve
  ) ;path->string
) ;define

;; 1. 缺少端口或令牌时返回 #f
(check (orca-coords #f '()) => #f)
(check (orca-coords #f (list (cons "ORCA_AGENT_HOOK_PORT" "8080"))) => #f)

;; 2. 仅进程环境变量提供坐标时也能解析
(let ((coords (orca-coords #f (env-coords-list))))
  (check (cdr (assq 'port coords)) => "9090")
  (check (cdr (assq 'token coords)) => "secret")
  (check (cdr (assq 'env coords)) => "staging")
  (check (cdr (assq 'version coords)) => "v1")
) ;let

;; 3. endpoint 文件优先于环境变量
(let* ((tmp-dir (tmp-dir-for "/tmp/gfcode-orca-coords-"))
       (endpoint-file (path->string (path-join (path tmp-dir) "endpoint.env")))
       (_ (mkdir tmp-dir))
      ) ;
  (write-endpoint-file endpoint-file)
  (let ((coords (orca-coords endpoint-file
                  (list (cons "ORCA_AGENT_HOOK_PORT" "1111")
                    (cons "ORCA_AGENT_HOOK_TOKEN" "envtok")
                    (cons "ORCA_AGENT_HOOK_ENV" "staging")
                    (cons "ORCA_AGENT_HOOK_VERSION" "v9")
                  ) ;list
                ) ;orca-coords
        ) ;coords
       ) ;
    (check (cdr (assq 'port coords)) => "7070")
    (check (cdr (assq 'token coords)) => "tok-from-file")
    (check (cdr (assq 'env coords)) => "prod")
    (check (cdr (assq 'version coords)) => "v9")
  ) ;let
  (rmdir tmp-dir)
) ;let*

;; 4. 不存在的 endpoint 文件容错：回退到环境变量坐标
(let ((coords (orca-coords "/nonexistent/gfcode-orca-endpoint.env"
                (list (cons "ORCA_AGENT_HOOK_PORT" "4242")
                  (cons "ORCA_AGENT_HOOK_TOKEN" "fallback-tok")
                ) ;list
              ) ;orca-coords
      ) ;coords
     ) ;
  (check (cdr (assq 'port coords)) => "4242")
  (check (cdr (assq 'token coords)) => "fallback-tok")
) ;let

(check-report)
