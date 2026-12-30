;; make-extension-ui
;; 在 worker 中构造通过通道调用前台的 UI 适配器。
;;
;; 语法
;; ----
;; (make-extension-ui events answers)
;; (make-extension-ui events answers custom-timeout-ms)
;;
;; 参数
;; ----
;; events：通往前台的事件通道；answers：兼容旧调用的默认回答通道；
;; custom-timeout-ms：select/editor/preview/custom 等待回答的默认超时毫秒数；
;; select/editor/preview 可选 options 传入 ((timeout . ms)) 时覆盖默认超时，
;; 传入 ((timeout . #f)) 时忽略超时持续等待，非法 timeout 抛出 type-error，
;; 等待期间周期性检查全局中止（pi-aborted?）。
;;
;; 返回值
;; ----
;; 过程关联表；状态更新不等待结果，编辑、选择与预览等待独立回答通道。
;; 超时或普通 Esc 返回 #f，迟到回复不会进入后续请求；
;; 关闭 dismiss、回答通道关闭或全局中止抛出 extension-ui-cancelled 终止请求，
;; 其他意外通道异常原样向上抛出而不重试。
;; widget 适配器接收 (title value [options])，旧调用发送 (extension_ui widget title value)，
;; 新调用追加 options 发送 (extension_ui widget title value options)。
;; select 可选附加 options alist（如 ((escape . #f))）时，事件形如
;; (extension_ui select title value options reply-chan)，末位仍是本次请求专用回答通道。
(import (scheme base)
  (liii check)
  (liii go)
  (gfcode app interactive extension-ui)
) ;import
(check-set-mode! 'report-failed)

(define (request-ui events answers results key timeout-ms)
  (let ((ui (make-extension-ui events answers timeout-ms)))
    (chan-send! results
      (case key
       ((select) ((cdr (assq 'select ui)) "choose" '("one" "two")))
       ((editor) ((cdr (assq 'editor ui)) "title" "initial"))
       ((preview) ((cdr (assq 'preview ui)) "notes" '("body")))
      ) ;case
      1000
    ) ;chan-send!
  ) ;let
) ;define

(define (event-head ev)
  (and (pair? ev) (list (car ev) (cadr ev) (caddr ev) (cadddr ev)))
) ;define

(let* ((events (make-chan 2))
       (answers (make-chan 1))
       (ui (make-extension-ui events answers))
      ) ;
  (check ((cdr (assq 'status ui)) "progress" #f) => #t)
  (check (chan-recv! events 1000 #f) => '(extension_ui status "progress" #f))
) ;let*

;; 正常回答：事件最后一项是本次请求专用回答通道
(let ((events (make-chan 4)) (answers (make-chan 1)) (results (make-chan 4)))
  (for-each
    (lambda (key head answer expected)
      (go (request-ui events answers results key 1000))
      (let ((ev (chan-recv! events 1000 #f)))
        (check (event-head ev) => head)
        (check-true (chan? (list-ref ev 4)))
        (chan-send! (list-ref ev 4) answer 1000)
        (check (chan-recv! results 1000 'missing) => expected)
      ) ;let
    ) ;lambda
    '(select editor preview)
    '((extension_ui select "choose" ("one" "two"))
      (extension_ui editor "title" "initial")
      (extension_ui preview "notes" ("body")))
    '("one" "" #t)
    '("one" "" #t)
  ) ;for-each
) ;let

;; 三种等待型请求都在毫秒级测试超时后返回 #f，不永久挂起 worker
(let ((events (make-chan 4)) (answers (make-chan 1)) (results (make-chan 4)))
  (for-each
    (lambda (key)
      (go (request-ui events answers results key 20))
      (check-true (pair? (chan-recv! events 1000 #f)))
      (check (chan-recv! results 1000 'missing) => #f)
    ) ;lambda
    '(select editor preview)
  ) ;for-each
) ;let

;; 超时请求的迟到回复留在自己的通道，不会被下一次请求误收
(let* ((events (make-chan 4)) (answers (make-chan 1)) (results (make-chan 4)))
  (go (request-ui events answers results 'select 20))
  (let ((old-reply (list-ref (chan-recv! events 1000) 4)))
    (check (chan-recv! results 1000 'missing) => #f)
    (chan-send! old-reply "late" 1000)
  ) ;let
  (go (request-ui events answers results 'editor 1000))
  (let ((new-reply (list-ref (chan-recv! events 1000) 4)))
    (chan-send! new-reply "fresh" 1000)
    (check (chan-recv! results 1000 'missing) => "fresh")
  ) ;let
) ;let*

(define (request-select-options events answers results)
  (let ((ui (make-extension-ui events answers 1000)))
    (chan-send! results
     ((cdr (assq 'select ui)) "choose" '("one") '((escape . #f)))
     1000
    ) ;chan-send!
  ) ;let
) ;define

(let ((events (make-chan 2)) (answers (make-chan 1)) (results (make-chan 1)))
  (go (request-select-options events answers results))
  (let ((ev (chan-recv! events 1000 #f)))
    (check (list (car ev) (cadr ev) (caddr ev) (cadddr ev) (list-ref ev 4))
      =>
      '(extension_ui select "choose" ("one") ((escape . #f)))
    ) ;check
    (check-true (chan? (list-ref ev 5)))
    (chan-send! (list-ref ev 5) "one" 1000)
    (check (chan-recv! results 1000 'missing) => "one")
  ) ;let
) ;let

(define (request-select-no-timeout events answers results)
  (let ((ui (make-extension-ui events answers 20)))
    (chan-send! results
     ((cdr (assq 'select ui)) "choose" '("one") '((timeout . #f)))
     1000
    ) ;chan-send!
  ) ;let
) ;define

;; ((timeout . #f)) 时忽略自定义短超时，持续等待回复
(let ((events (make-chan 4)) (answers (make-chan 1)) (results (make-chan 4)))
  (go (request-select-no-timeout events answers results))
  (let ((ev (chan-recv! events 1000 #f)))
    (check-true (pair? ev))
    (check (chan-try-recv! results 'waiting) => 'waiting)
    (chan-send!
      (list-ref ev (if (= (length ev) 5) 4 5))
      "one"
      1000
    ) ;chan-send!
    (check (chan-recv! results 1000 'missing) => "one")
  ) ;let
) ;let

(define (request-select-custom-timeout events answers results timeout-opt)
  (let ((ui (make-extension-ui events answers 2000)))
    (chan-send! results
      ((cdr (assq 'select ui)) "choose" '("one") (list (cons 'timeout timeout-opt)))
      1000
    ) ;chan-send!
  ) ;let
) ;define

(define (request-select-symbol-items events answers results)
  (let ((ui (make-extension-ui events answers 20)))
    (chan-send! results
      ((cdr (assq 'select ui)) "choose" '((timeout . #f) (key . val)))
      1000
    ) ;chan-send!
  ) ;let
) ;define

;; ((timeout . 20)) 自定义正整数超时覆盖默认超时并按时超时返回 #f
(let ((events (make-chan 2)) (answers (make-chan 1)) (results (make-chan 1)))
  (go (request-select-custom-timeout events answers results 20))
  (let ((ev (chan-recv! events 1000 #f)))
    (check-true (pair? ev))
    (check (chan-recv! results 1000 'missing) => #f)
  ) ;let
) ;let

;; value 自身为 symbol 键 alist 且未传 options 时，不被误判为 options
(let ((events (make-chan 2)) (answers (make-chan 1)) (results (make-chan 1)))
  (go (request-select-symbol-items events answers results))
  (let ((ev (chan-recv! events 1000 #f)))
    (check-true (pair? ev))
    (check (chan-recv! results 1000 'missing) => #f)
  ) ;let
) ;let

;; timeout 为非正整数且非 #f 时抛出 type-error
(let ((events (make-chan 2)) (answers (make-chan 1)))
  (let ((ui (make-extension-ui events answers 1000)))
    (check-catch 'type-error
      ((cdr (assq 'select ui)) "choose" '("one") '((timeout . 0)))
    ) ;check-catch
    (check-catch 'type-error
      ((cdr (assq 'select ui)) "choose" '("one") '((timeout . -10)))
    ) ;check-catch
    (check-catch 'type-error
      ((cdr (assq 'select ui)) "choose" '("one") '((timeout . "bad")))
    ) ;check-catch
  ) ;let
) ;let

(check-report)
