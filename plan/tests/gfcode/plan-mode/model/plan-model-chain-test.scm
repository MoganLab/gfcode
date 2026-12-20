;; plan-model-chain
;; 仅按 Plan 阶段与配置中的节点列表选择链，不探活或检查凭据。
;;
;; 语法
;; ----
;; (plan-model-chain state dir)
;;
;; 参数
;; ----
;; state : Plan 状态。
;; dir : 会话配置目录或 #f。
;;
;; 返回值
;; ----
;; 规划返回 "best"，执行返回 "fast"。普通态、缺失配置或目标链无节点返回 #f。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii path)
  (liii uuid)
  (liii shutil)
  (liii pi code all-in-one loader)
  (gfcode plan-mode state)
  (gfcode plan-mode model)
) ;import
(check-set-mode! 'report-failed)

(define dir (path->string (path-join (path-temp-dir) (uuid4))))

(define file (resolve-all-in-one-config-path dir))

(define planning (toggle-plan initial-state '()))

(define executing (start-execution (accept-plan planning '("task"))))

(define (choices)
  (map (lambda (s) (plan-model-chain s dir))
    (list planning executing initial-state)
  ) ;map
) ;define

(define (configure chains)
  (path-write-text file
    (string-append "{\"provider\":\"all-in-one\",\"chains\":[" chains "]}")
  ) ;path-write-text
) ;define

(define best
  "{\"id\":\"best\",\"nodes\":[{\"provider\":\"offline\",\"model\":\"a\"}]}"
) ;define

(define fast
  "{\"id\":\"fast\",\"nodes\":[{\"provider\":\"unknown\",\"model\":\"b\"}]}"
) ;define
(dynamic-wind (lambda () (path-mkdir (path dir) :parents #t))
  (lambda ()
    (check (choices) => '(#f #f #f))
    (check (file-exists? file) => #f)
    (ensure-all-in-one-config! dir)
    (check (choices) => '(#f #f #f))
    (configure best)
    (check (choices) => '("best" #f #f))
    (configure fast)
    (check (choices) => '(#f "fast" #f))
    (configure (string-append fast "," best))
    (check (choices) => '("best" "fast" #f))
    (configure "{\"id\":\"best\",\"nodes\":[{\"provider\":\"x\"}]},{\"id\":\"fast\",\"nodes\":[]}"
    ) ;configure
    (check (choices) => '(#f #f #f))
  ) ;lambda
  (lambda () (rmtree dir #t))
) ;dynamic-wind

(check-report)
