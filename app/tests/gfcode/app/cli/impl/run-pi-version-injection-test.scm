;; run-pi-version-injection
;; 非交互 CLI 入口在分发前把 gfcode 版本号注入请求配置。
;;
;; 语法
;; ----
;; 无导出函数；通过 run-pi 验证非交互分支的版本注入。
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; 无；断言全部通过时无输出。

(import (liii check)
  (liii json)
  (liii path)
  (liii sys)
  (liii os)
  (liii tempfile)
  (liii pi code cli args)
  (liii pi ai config runtime)
  (liii pi code core extensions)
  (gfcode app cli impl)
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
    (let ((saved (getenv "PI_CODING_AGENT_DIR"))
          (captured (vector #f))
          (api (make-extension-api))
         ) ;
      (let ((reg (extension-api-registry api)))
        (register-flag! reg
          (make-extension-flag-def "--ua-probe" "UA probe" :key 'ua-probe)
        ) ;register-flag!
        (register-flow! reg
          (make-extension-flow-def 'ua-probe-flow
            (lambda (parsed) (pi-args-ref parsed 'ua-probe))
            (lambda (parsed cfg mode initial-msg) (vector-set! captured 0 cfg) 0)
            :local? #t
          ) ;make-extension-flow-def
        ) ;register-flow!
        (dynamic-wind (lambda () (putenv "PI_CODING_AGENT_DIR" dir))
          (lambda ()
            (with-extension-registry reg
              (lambda () (check (run-pi '("gf" "pi" "--ua-probe" "--print"
                                          "ping")) => 0))
            ) ;with-extension-registry
          ) ;lambda
          (lambda ()
            (if saved (putenv "PI_CODING_AGENT_DIR" saved) (unsetenv "PI_CODING_AGENT_DIR"))
          ) ;lambda
        ) ;dynamic-wind
        (let ((cfg (vector-ref captured 0)))
          (check-true (or (pair? cfg) (pi-config? cfg)))
          (check (pi-cfg-ref cfg 'gfcode-version) => %expected-version)
        ) ;let
      ) ;let
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)
