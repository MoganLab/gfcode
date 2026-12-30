;; pi-tui-agent-worker 版本注入
;; 交互 worker 初始化运行配置时注入 gfcode-version，并传给扩展命令上下文。
;;
;; 语法
;; ----
;; (pi-tui-agent-worker jobs-chan event-chan abort-chan)
;;
;; 参数
;; ----
;; 通过临时 PI_CODING_AGENT_DIR 隔离配置，投递扩展命令任务后关闭 jobs-chan。
;;
;; 返回值
;; ----
;; 无；断言扩展命令收到的 config 含 gfproject.json 的 package.version。

(import (scheme base)
  (liii check)
  (liii go)
  (liii os)
  (liii json)
  (liii path)
  (liii sys)
  (liii tempfile)
  (liii pi ai config runtime)
  (liii pi code core extensions)
  (gfcode app interactive worker)
) ;import

(check-set-mode! 'report-failed)

(define %expected-version
  (let loop
    ((p (path-parent (path (library-file)))) (n 0))
    (if (> n 8)
      #f
      (let ((file (path-join p "gfproject.json")))
        (if (path-file? file)
          (json-ref-string (json-ref (string->json (path-read-text file)) "package")
            "version"
            #f
          ) ;json-ref-string
          (loop (path-parent p) (+ n 1))
        ) ;if
      ) ;let
    ) ;if
  ) ;let
) ;define

(with-temp-dir
  (lambda (dir)
    (let ((previous (default-extension-registry))
          (api (make-extension-api))
          (saved (getenv "PI_CODING_AGENT_DIR"))
          (captured (vector #f))
         ) ;
      (let ((reg (extension-api-registry api)))
        (register-command! reg
          (make-extension-command-def "ua-capture"
            "Capture config"
            (lambda (args ctx) (vector-set! captured 0 (cdr (assq 'config ctx))) #t)
          ) ;make-extension-command-def
        ) ;register-command!
        (let ((jobs (make-chan 4)) (events (make-chan 16)))
          (chan-send! jobs '(extension_command "ua-capture" ""))
          (chan-close! jobs)
          (dynamic-wind (lambda ()
                          (putenv "PI_CODING_AGENT_DIR" dir)
                          (set-default-extension-registry! reg)
                        ) ;lambda
            (lambda () (pi-tui-agent-worker jobs events (make-chan 4)))
            (lambda ()
              (set-default-extension-registry! previous)
              (if saved (putenv "PI_CODING_AGENT_DIR" saved) (unsetenv "PI_CODING_AGENT_DIR"))
            ) ;lambda
          ) ;dynamic-wind
        ) ;let
      ) ;let
      (let ((cfg (vector-ref captured 0)))
        (check-true (or (pair? cfg) (pi-config? cfg)))
        (check (pi-cfg-ref cfg 'gfcode-version) => %expected-version)
      ) ;let
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)
