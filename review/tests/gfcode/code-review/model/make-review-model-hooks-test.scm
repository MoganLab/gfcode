;; make-review-model-hooks
;; review 模型生命周期：默认 best、手动选模、页脚覆盖与退出恢复。
;;
;; 语法
;; ----
;; (make-review-model-hooks base-cfg ctx)
;;
;; 参数
;; ----
;; base-cfg : alist，请求基础配置。
;; ctx : alist，含 extension-context、可选 model-restorer。
;;
;; 返回值
;; ----
;; alist，含 prepare 与 isolate 过程。

(import (scheme base)
  (liii check)
  (liii path)
  (liii uuid)
  (liii shutil)
  (liii pi code config)
  (liii pi code core extensions)
  (gfcode code-review model)
) ;import

(check-set-mode! 'report-failed)

(define dir (path->string (path-join (path-temp-dir) (uuid4))))
(path-mkdir (path dir) :parents #t)
(path-write-text (path-join dir "all-in-one.json")
  "{\"provider\":\"all-in-one\",\"chains\":[{\"id\":\"best\",\"nodes\":[{\"provider\":\"stub\",\"model\":\"planner\"}]}]}"
) ;path-write-text

(define base-cfg
  (list (cons 'provider "stub")
    (cons 'model-id "A")
    (cons 'config-dir dir)
    '(api-key . "key")
  ) ;list
) ;define

(define (run-case proc)
  (let ((ui '()) (restored '()) (captured-emit #f))
    (let* ((extra
             (list
               (cons 'ui (lambda (key . args) (set! ui (cons (cons key args) ui))))
               (cons 'get-request-model (lambda () '("stub" . "A")))
             ) ;list
           ) ;extra
           (ctx
             (list (cons 'extension-context (make-extension-context :extra extra))
               (cons 'model-restorer (lambda (p m) (set! restored (cons (cons p m) restored))))
             ) ;list
           ) ;ctx
           (cfg-with-prepare
             (pi-cfg-set base-cfg
               'prepare-request
               (lambda (req-cfg)
                 (set! captured-emit (pi-cfg-ref req-cfg 'emit-extension-event))
                 req-cfg
               ) ;lambda
             ) ;pi-cfg-set
           ) ;cfg-with-prepare
           (hooks (make-review-model-hooks cfg-with-prepare ctx))
           (prepare (cdr (assq 'prepare hooks)))
           (isolate (cdr (assq 'isolate hooks)))
          ) ;
      (proc prepare
        isolate
        (lambda (name . args) (if captured-emit (apply captured-emit name args) #f))
      ) ;proc
      (list (map car (reverse ui)) (reverse restored))
    ) ;let*
  ) ;let
) ;define

(let ((res
        (run-case
          (lambda (prepare isolate emit)
            (isolate
              (lambda ()
                (check (pi-cfg-ref (prepare base-cfg) 'provider) => "all-in-one")
                (check (pi-cfg-ref (prepare base-cfg) 'model-id) => "best")
                (check (pi-cfg-ref (prepare base-cfg) 'api-key) => #f)
              ) ;lambda
            ) ;isolate
          ) ;lambda
        ) ;run-case
      ) ;res
     ) ;
  (check (car res) => '(model-override model-override))
  (check (cadr res) => '(("stub" . "A")))
) ;let

(let ((res
        (run-case
          (lambda (prepare isolate emit)
            (isolate
              (lambda ()
                (check (pi-cfg-ref (prepare base-cfg) 'model-id) => "best")
                (let ((out
                        (prepare (pi-cfg-merge base-cfg '((provider . "other")
                                                          (model-id . "B"))))
                      ) ;out
                     ) ;
                  (check (pi-cfg-ref out 'provider) => "other")
                  (check (pi-cfg-ref out 'model-id) => "B")
                ) ;let
              ) ;lambda
            ) ;isolate
          ) ;lambda
        ) ;run-case
      ) ;res
     ) ;
  (check (car res) => '(model-override model-override model-override))
  (check (cadr res) => '(("stub" . "A")))
) ;let

(let ((res
        (run-case
          (lambda (prepare isolate emit)
            (check-catch 'boom (isolate (lambda () (error 'boom "fail"))))
          ) ;lambda
        ) ;run-case
      ) ;res
     ) ;
  (check (cadr res) => '(("stub" . "A")))
) ;let

(rmtree dir #t)

(check-report)
