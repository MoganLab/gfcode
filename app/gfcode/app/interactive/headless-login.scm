;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License.

(define-library (gfcode app interactive headless-login)
  (export make-headless-login headless-login? headless-login-id
    headless-login-url headless-login-ready! headless-login-invalid!
    headless-login-close! headless-login-cursor-position
  ) ;export
  (import (scheme base)
    (liii string)
    (liii tui)
    (liii tui component)
    (only (gfcode app interactive views theme) %fg-title %fg-accent %ansi-reset)
  ) ;import
  (begin
    (define-record-type <headless-login>
      (make-form id read-url! submit! cancel! close! copy! url editors field status)
      form?
      (id form-id)
      (read-url! form-read-url!)
      (submit! form-submit!)
      (cancel! form-cancel!)
      (close! form-close!)
      (copy! form-copy!)
      (url form-url set-url!)
      (editors form-editors set-editors!)
      (field form-field set-field!)
      (status form-status set-status!)
    ) ;define-record-type

    (define (headless-login? comp)
      (and (component? comp) (form? (component-data comp)))
    ) ;define

    (define (headless-login-id comp)
      (form-id (component-data comp))
    ) ;define

    (define (headless-login-url comp)
      (form-url (component-data comp))
    ) ;define

    (define (headless-login-ready! comp)
      (let ((form (component-data comp)))
        (when (eq? (form-status form) 'starting)
          (set-url! form ((form-read-url! form)))
          (set-status! form 'ready)
        ) ;when
      ) ;let
    ) ;define

    (define (new-editors)
      (list (make-text-input) (make-text-input) (make-text-input))
    ) ;define

    (define (headless-login-invalid! comp)
      (let ((form (component-data comp)))
        (set-editors! form (new-editors))
        (set-field! form 0)
        (set-status! form 'invalid)
      ) ;let
    ) ;define

    (define (headless-login-close! comp)
      (let ((form (component-data comp)))
        (unless (eq? (form-status form) 'closed)
          (set-status! form 'closed)
          ((form-close! form))
          (set-url! form #f)
          (set-editors! form (new-editors))
        ) ;unless
      ) ;let
    ) ;define

    (define labels '("授权回执 gf1.…" "code" "state"))

    (define (prefix form index)
      (string-append (list-ref labels index)
        (if (= index (form-field form)) " > " " : ")
      ) ;string-append
    ) ;define

    (define (intro form width)
      (append (list (string-append %fg-title
                      "gfcode-go-cn · OAuth（无图形化界面）"
                      %ansi-reset
                    ) ;string-append
              ) ;list
        (wrap-text "1. 复制完整链接，在自己的浏览器中打开（Ctrl+Y 复制链接）："
          width
        ) ;wrap-text
        (if (form-url form)
          (wrap-text (form-url form) width)
          '("正在准备授权链接…")
        ) ;if
        (wrap-text "2. 登录并确认授权。若无法跳转回 gfcode，请从结果页粘贴 gf1.… 回执，或分别填写 code 和 state。"
          width
        ) ;wrap-text
        '("")
      ) ;append
    ) ;define

    (define (active form)
      (list-ref (form-editors form) (form-field form))
    ) ;define

    (define (headless-login-cursor-position comp width)
      (let* ((form (component-data comp))
             (field (form-field form))
             (col (+ (display-width (prefix form field)) (editor-display-col (active form))))
            ) ;
        (list (+ (length (intro form width)) field) (min col (max 0 (- width 1))))
      ) ;let*
    ) ;define

    (define (masked-line form index width)
      (let* ((label (prefix form index))
             (room (max 0 (- width (display-width label) 1)))
             (ed (list-ref (form-editors form) index))
             (size (min room (display-width (editor-text ed))))
            ) ;
        (string-append label (make-string size #\*))
      ) ;let*
    ) ;define

    (define (hint form)
      (case (form-status form)
            ((submitted) "正在校验授权结果…")
            ((invalid) "授权结果无效，请重新填写。")
            ((incomplete) "请填写回执，或同时填写 code 和 state。")
            (else "等待授权结果，最多 3 分钟。")
      ) ;case
    ) ;define

    (define (render comp width)
      (let ((form (component-data comp)))
        (append (intro form width)
          (map (lambda (index) (masked-line form index width)) '(0 1 2))
          (list ""
            (string-append %fg-accent
              "Tab 切换    Enter 提交    Esc 取消"
              %ansi-reset
            ) ;string-append
            (hint form)
          ) ;list
        ) ;append
      ) ;let
    ) ;define

    (define (submit! form)
      (let ((fields (map editor-expanded-text (form-editors form))))
        (cond
         ((and (string-null? (car fields))
            (or (string-null? (cadr fields)) (string-null? (caddr fields)))
          ) ;and
          (set-status! form 'incomplete)
         ) ;
         (else (set-status! form 'submitted)
           (apply (form-submit! form) fields)
           (set-editors! form (new-editors))
         ) ;else
        ) ;cond
        #t
      ) ;let
    ) ;define

    (define (handle-input comp key)
      (let ((form (component-data comp)))
        (cond ((eq? (form-status form) 'closed) #t)
              ((memq key '(escape ctrl-c)) ((form-cancel! form)) #t)
              ((not (form-url form)) #t)
              ((eq? key 'ctrl-y) ((form-copy! form) (form-url form)) #t)
              ((eq? (form-status form) 'submitted) #t)
              ((eq? key 'tab) (set-field! form (modulo (+ 1 (form-field form)) 3)) #t)
              ((eq? key 'enter) (submit! form))
              (else (set-status! form 'ready) (component-handle-input (active form) key))
        ) ;cond
      ) ;let
    ) ;define

    (define (make-headless-login id read-url! submit! cancel! close! copy!)
      (let ((comp (make-component :render render :handle-input handle-input)))
        (component-data-set! comp
          (make-form id
            read-url!
            submit!
            cancel!
            close!
            copy!
            #f
            (new-editors)
            0
            'starting
          ) ;make-form
        ) ;component-data-set!
        comp
      ) ;let
    ) ;define
  ) ;begin
) ;define-library
