;; orca-inject!
;; 通过扩展上下文的 ui 回调把预填文本注入编辑器（set-editor-text）。注入失败
;; （无 ui 回调、空白文本、回调抛错）只记录日志，返回 #f，绝不抛出。
;;
;; 语法
;; ----
;; (orca-inject! ctx text)
;;
;; 参数
;; ----
;; ctx : (or #f extension-context?)
;; 扩展上下文，extra 中含 ui 回调。
;;
;; text : string?
;; 待注入文本，空白不注入。
;;
;; 返回值
;; ----
;; (or #f #t)
;; 注入成功返回 #t，失败返回 #f。

(import (scheme base)
  (liii check)
  (liii string)
  (liii pi code core extensions)
  (gfcode orca-prefill)
) ;import

(check-set-mode! 'report-failed)

(define (make-ui-context ui-callback)
  (make-extension-context
    :session-id "/tmp/fake-prefill.jsonl"
    :cwd        "."
    :model      #f
    :registry   (make-extension-registry)
    :extra      (list (cons 'ui ui-callback))
    :notify     #f
    :has-ui     #f
  ) ;make-extension-context
) ;define

;; 1. 通过 ui 回调发送 set-editor-text
(let ((captured #f))
  (let ((ctx
          (make-ui-context (lambda (key . args) (set! captured (cons key args)) #t))
        ) ;ctx
       ) ;
    (check (orca-inject! ctx "prefill me") => #t)
    (check (car captured) => 'set-editor-text)
    (check (cadr captured) => "prefill me")
  ) ;let
) ;let

;; 2. 空/空白文本不注入
(let ((called #f))
  (let ((ctx (make-ui-context (lambda (key . args) (set! called #t) #t))))
    (check (orca-inject! ctx "   ") => #f)
    (check called => #f)
    (check (orca-inject! ctx "") => #f)
    (check called => #f)
  ) ;let
) ;let

;; 3. 无 ui 回调时不注入、不抛出
(let ((ctx (make-ui-context #f)))
  (check (orca-inject! ctx "text") => #f)
) ;let

;; 4. ui 回调抛错时不传播，返回 #f
(let ((ctx (make-ui-context (lambda (key . args) (error 'boom "fail")))))
  (check (orca-inject! ctx "text") => #f)
) ;let

;; 5. 非字符串文本不注入
(let ((ctx (make-ui-context (lambda (key . args) #t))))
  (check (orca-inject! ctx #f) => #f)
) ;let

(check-report)
