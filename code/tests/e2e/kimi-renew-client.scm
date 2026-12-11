;; 并发测试子进程，在同一旧快照上等待父进程放行。
(import (scheme base)
  (scheme process-context)
  (scheme file)
  (liii path)
  (liii time)
  (liii pi ai config runtime)
  (liii pi code config oauth-hook)
  (liii pi code config models-http-list kimi-coding)
) ;import
(let* ((args (command-line))
       (dir (caddr args))
       (id (cadddr args))
       (cfg
         (pi-sync-oauth-refresh-hook `((provider . "kimi-coding")
                                       (config-dir . ,dir))
           '()
         ) ;pi-sync-oauth-refresh-hook
       ) ;cfg
      ) ;
  (path-write-text (path-join dir (string-append "ready-" id)) "1")
  (let loop
    ((n 500))
    (unless (file-exists? (path->string (path-join dir "go")))
      (when (zero? n)
        (error "Barrier timed out")
      ) ;when
      (sleep 0.02)
      (loop (- n 1))
    ) ;unless
  ) ;let
  (parameterize
    ((%kimi-http
       (lambda args
         (path-write-text (path-join dir (string-append "get-" id)) "1")
         (cons 200 "{\"data\":[]}")
       ) ;lambda
     ) ;%kimi-http
    ) ;
    (unless (equal? ((pi-cfg-ref cfg 'request-oauth-key) cfg) "stub-access-token-2")
      (error "Refresh failed")
    ) ;unless
  ) ;parameterize
) ;let*
