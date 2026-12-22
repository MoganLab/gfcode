;; review-default-chain
;; review 默认链选择：仅在本地配置含 best 且节点非空时返回 "best"。
;;
;; 语法
;; ----
;; (review-default-chain dir)
;;
;; 参数
;; ----
;; dir : string?，配置目录；为 #f 时返回 #f。
;;
;; 返回值
;; ----
;; string?，best 链存在且含节点时返回 "best"，否则返回 #f。
;; 配置缺失、解析失败或 best 链无节点均返回 #f，不回退创建配置文件。

(set! *load-path*
  (append '("../review" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight")
    *load-path*
  ) ;append
) ;set!

(import (scheme base)
  (liii check)
  (liii path)
  (liii uuid)
  (liii shutil)
  (liii pi ai message)
  (liii pi code config)
  (liii pi code core extensions)
  (gfcode code-review model)
) ;import

(check-set-mode! 'report-failed)

(define dir (path->string (path-join (path-temp-dir) (uuid4))))

(define (write-cfg text)
  (path-write-text (path-join dir "all-in-one.json") text)
) ;define

(path-mkdir (path dir) :parents #t)

(dynamic-wind (lambda () #t)
  (lambda ()
    (check (review-default-chain #f) => #f)
    (check (review-default-chain dir) => #f)
    (write-cfg "{\"provider\":\"all-in-one\",\"chains\":[{\"id\":\"best\",\"nodes\":[]}]}"
    ) ;write-cfg
    (check (review-default-chain dir) => #f)
    (write-cfg "{\"provider\":\"all-in-one\",\"chains\":[{\"id\":\"best\",\"nodes\":[{\"provider\":\"stub\",\"model\":\"planner\"}]}]}"
    ) ;write-cfg
    (check (review-default-chain dir) => "best")
    (write-cfg "{\"provider\":\"all-in-one\",\"chains\":[{\"id\":\"fast\",\"nodes\":[{\"provider\":\"stub\",\"model\":\"x\"}]}]}"
    ) ;write-cfg
    (check (review-default-chain dir) => #f)
  ) ;lambda
  (lambda () (rmtree dir #t))
) ;dynamic-wind

(check-report)
