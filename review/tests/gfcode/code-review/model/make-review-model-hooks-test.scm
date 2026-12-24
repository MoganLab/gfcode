;; make-review-model-hooks
;; review 模型生命周期：默认 best、显式选模标记、isolate 不恢复与命令级一次性恢复。
;; sink 置位 manual? 后（含显式选回原模型）不再套用 best，且不依赖模型值变化；
;; isolate 退出只清除临时页脚覆盖，restore 幂等并恢复 entry-model（缺省 base-cfg 模型）。
;; 普通快照或普通 base-prepare 变化不带 sink 时不解除 best。

;; 语法
;; ----
;; (make-review-model-hooks base-cfg ctx)
;;
;; 参数
;; ----
;; base-cfg : alist，请求基础配置。
;; ctx : alist，含 extension-context、可选 entry-model 与可选 model-restorer。
;;
;; 返回值
;; ----
;; alist，含 prepare、isolate、restore、sink 四个过程。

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

(define (run-case proc . opt-ctx-overrides)
  (let ((ui-box (vector '()))
        (restored-box (vector '()))
        (captured-emit-box (vector #f))
        (getter-calls 0)
       ) ;
    (let* ((extra
             (list
               (cons 'ui
                 (lambda (key . args)
                   (vector-set! ui-box 0 (cons (cons key args) (vector-ref ui-box 0)))
                 ) ;lambda
               ) ;cons
               (cons 'get-request-model
                 (lambda ()
                   (set! getter-calls (+ getter-calls 1))
                   (chan-recv! (make-chan 0) (cons "other" . "B"))
                 ) ;lambda
               ) ;cons
             ) ;list
           ) ;extra
           (ctx
             (append (if (pair? opt-ctx-overrides) (car opt-ctx-overrides) '())
               (list (cons 'extension-context (make-extension-context :extra extra))
                 (cons 'model-restorer
                   (lambda (p m)
                     (vector-set! restored-box 0 (cons (cons p m) (vector-ref restored-box 0)))
                   ) ;lambda
                 ) ;cons
               ) ;list
             ) ;append
           ) ;ctx
           (cfg-with-prepare
             (pi-cfg-set base-cfg
               'prepare-request
               (lambda (req-cfg)
                 (vector-set! captured-emit-box 0 (pi-cfg-ref req-cfg 'emit-extension-event))
                 req-cfg
               ) ;lambda
             ) ;pi-cfg-set
           ) ;cfg-with-prepare
           (hooks (make-review-model-hooks cfg-with-prepare ctx))
           (prepare (cdr (assq 'prepare hooks)))
           (isolate (cdr (assq 'isolate hooks)))
           (restore-fn (cdr (assq 'restore hooks)))
           (sink (cdr (assq 'sink hooks)))
          ) ;
      (proc prepare
        isolate
        restore-fn
        sink
        (lambda (name . args)
          (let ((e (vector-ref captured-emit-box 0)))
            (if e (apply e name args) #f)
          ) ;let
        ) ;lambda
      ) ;proc
      (list (map car (reverse (vector-ref ui-box 0)))
        (reverse (vector-ref restored-box 0))
        getter-calls
      ) ;list
    ) ;let*
  ) ;let
) ;define

(let ((res
        (run-case
          (lambda (prepare isolate restore-fn sink emit)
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
  (check (cadr res) => '())
  (check (caddr res) => 0)
) ;let

(let ((res
        (run-case
          (lambda (prepare isolate restore-fn sink emit)
            (isolate
              (lambda ()
                (check (pi-cfg-ref (prepare base-cfg) 'model-id) => "best")
                (let ((out
                        (prepare (pi-cfg-merge base-cfg '((provider . "other")
                                                          (model-id . "B"))))
                      ) ;out
                     ) ;
                  (check (pi-cfg-ref out 'model-id) => "best")
                  (sink)
                  (let ((chosen
                          (prepare (pi-cfg-merge base-cfg '((provider . "other")
                                                            (model-id . "B"))))
                        ) ;chosen
                       ) ;
                    (check (pi-cfg-ref chosen 'provider) => "other")
                    (check (pi-cfg-ref chosen 'model-id) => "B")
                    (check (pi-cfg-ref chosen 'api-key) => "key")
                  ) ;let
                  (let ((kept (prepare (pi-cfg-merge base-cfg '((model-id . "B"))))))
                    (check (pi-cfg-ref kept 'model-id) => "B")
                  ) ;let
                ) ;let
              ) ;lambda
            ) ;isolate
          ) ;lambda
        ) ;run-case
      ) ;res
     ) ;
  (check (car res) => '(model-override model-override))
  (check (cadr res) => '())
) ;let

(let ((res
        (run-case
          (lambda (prepare isolate restore-fn sink emit)
            (isolate
              (lambda ()
                (check (pi-cfg-ref (prepare base-cfg) 'model-id) => "best")
                (sink)
                (check (pi-cfg-ref (prepare base-cfg) 'model-id) => "A")
              ) ;lambda
            ) ;isolate
            (restore-fn)
            (restore-fn)
          ) ;lambda
        ) ;run-case
      ) ;res
     ) ;
  (check (cadr res) => '(("stub" . "A")))
) ;let

(let ((res
        (run-case
          (lambda (prepare isolate restore-fn sink emit)
            (isolate
              (lambda ()
                (check (pi-cfg-ref (prepare base-cfg) 'model-id) => "best")
                (sink)
                (let ((after-sink (prepare (pi-cfg-merge base-cfg '((model-id
                                                                      . "planner"))))))
                  (check (pi-cfg-ref after-sink 'model-id) => "planner")
                ) ;let
              ) ;lambda
            ) ;isolate
            (restore-fn)
            (restore-fn)
          ) ;lambda
          (list (cons 'entry-model '("stub" . "planner")))
        ) ;run-case
      ) ;res
     ) ;
  (check (cadr res) => '(("stub" . "planner")))
) ;let

(let ((res
        (run-case
          (lambda (prepare isolate restore-fn sink emit)
            (check-catch 'boom (isolate (lambda () (error 'boom "fail"))))
            (restore-fn)
          ) ;lambda
        ) ;run-case
      ) ;res
     ) ;
  (check (cadr res) => '(("stub" . "A")))
) ;let

(let* ((hooks (make-review-model-hooks base-cfg '()))
       (restore-fn (cdr (assq 'restore hooks)))
      ) ;
  (restore-fn)
  (check
    (pi-cfg-ref ((cdr (assq 'prepare hooks)) base-cfg) 'model-id)
    =>
    "best"
  ) ;check
) ;let*

(rmtree dir #t)

(check-report)
