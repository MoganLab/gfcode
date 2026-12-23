;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; 计划另存组件：让用户在预览后把当前计划 Markdown 全文写入指定 .md 文件。
;; 规划态经扩展 custom UI（工厂名 "plan-save"）调用，执行态回看直接挂载，
;; 两者共用本组件。
(define-library (gfcode app interactive plan-save)
  (export make-plan-save-component
    make-plan-save-extension-component
    plan-save-extension-factory
  ) ;export
  (import (scheme base)
    (liii string)
    (liii list)
    (only (liii unicode) utf8-make-string)
    (only (liii path)
      path
      path->string
      path-absolute?
      path-expanduser
      path-resolve
      path-join
      path-parent
      path-suffix
      path-exists?
      path-mkdir
      path-write-text
    ) ;only
    (only (srfi srfi-13) string-suffix?)
    (liii tui)
    (liii tui component)
    (liii pi code core extensions)
    (gfcode app interactive views theme)
  ) ;import
  (begin
    (define (md-suffix? s)
      (let ((n (string-length s)))
        (and (>= n 3) (string=? (substring s (- n 3) n) ".md"))
      ) ;let
    ) ;define

    (define (resolve-target raw cwd)
      (if (and (string? raw) (md-suffix? raw))
        (let* ((p (path-expanduser (path raw)))
               (abs (if (path-absolute? p) p (path-join cwd p)))
              ) ;
          (path->string (path-resolve abs))
        ) ;let*
        #f
      ) ;if
    ) ;define

    (define (write-plan! target markdown)
      (catch #t
        (lambda ()
          (let ((parent (path-parent (path target))))
            (when (and parent (not (path-exists? parent)))
              (path-mkdir parent :parents #t :exist-ok #t)
            ) ;when
            (path-write-text (path target) markdown)
          ) ;let
          #t
        ) ;lambda
        (lambda args #f)
      ) ;catch
    ) ;define

    (define (border width)
      (string-append %fg-border (utf8-make-string (max 1 width) #\─) %ansi-reset)
    ) ;define

    (define (styled color text)
      (string-append color text %ansi-reset)
    ) ;define

    ;; 状态：editing 输入路径；confirming 文件已存在需确认覆盖；done 回调。
    ;; message 显示行（错误/提示），非空时渲染在提示下方。
    (define (make-plan-save-component markdown cwd done)
      (define state 'editing)
      (define message #f)
      (define target #f)
      (define ed (make-text-input "" :focused #t))
      (define (reset-editor!)
        (set! ed (make-text-input "" :focused #t))
      ) ;define
      (define (set-message! text)
        (set! message text)
      ) ;define
      (define (try-save raw)
        (let ((resolved (resolve-target raw cwd)))
          (cond ((not resolved) (set-message! "Path must end with .md") #f)
                ((path-exists? (path resolved))
                 (set! target resolved)
                 (set! state 'confirming)
                 (set-message! #f)
                 #f
                ) ;
                (else (if (write-plan! resolved markdown)
                        (begin
                          (set! target resolved)
                          (done resolved)
                        ) ;begin
                        (set-message! "Cannot write plan to the file.")
                      ) ;if
                ) ;else
          ) ;cond
        ) ;let
      ) ;define
      (define (confirm-overwrite!)
        (if (write-plan! target markdown)
          (done target)
          (begin
            (set-message! "Cannot write plan to the file.")
            (set! state 'editing)
          ) ;begin
        ) ;if
      ) ;define
      (define (cancel!)
        (done #f)
      ) ;define
      (define (render width)
        (let ((w (max 1 width)))
          (append (list (border w) "")
            (list (styled (string-append %fg-accent "\x1b;[1m") " Save plan.md as:"))
            '("")
            (if (eq? state 'editing)
              (append (list (styled %fg-dim " Enter a .md file path:"))
                (component-render ed w)
              ) ;append
              (list (styled %fg-output
                      (string-append " File exists: "
                        target
                        "\n Overwrite? Enter confirm • Esc cancel"
                      ) ;string-append
                    ) ;styled
              ) ;list
            ) ;if
            (if message
              (append '("") (list (styled %fg-warning (string-append " " message))))
              '()
            ) ;if
            '("")
            (if (eq? state 'editing)
              (list (styled %fg-output " Enter save • Esc cancel"))
              '()
            ) ;if
            (list (border w))
          ) ;append
        ) ;let
      ) ;define
      (define (handle key)
        (cond
         ((eq? state 'confirming)
          (case key
           ((enter) (confirm-overwrite!))
           ((escape ctrl-c) (set! state 'editing) (set! target #f) (set-message! #f))
           (else #t)
          ) ;case
         ) ;
         ((memq key '(escape ctrl-c)) (cancel!))
         ((eq? key 'enter)
          (let ((raw (string-trim-both (editor-text ed))))
            (if (string-null? raw) (set-message! "Path must end with .md") (try-save raw))
          ) ;let
         ) ;
         (else (component-handle-input ed key))
        ) ;cond
        #t
      ) ;define
      (make-component
        :render       (lambda (comp width) (render width))
        :handle-input (lambda (comp key) (handle key))
      ) ;make-component
    ) ;define

    ;; 扩展组件包装：规划态经 custom UI 工厂调用，done 回传目标路径或 #f。
    (define (make-plan-save-extension-component markdown cwd done)
      (let ((comp (make-plan-save-component markdown cwd done)))
        (make-extension-component
          :render       (lambda (width) (component-render comp width))
          :handle-input (lambda (key) (component-handle-input comp key) #t)
        ) ;make-extension-component
      ) ;let
    ) ;define

    ;; 工厂：args 形如 (list markdown cwd)，done 为前台回调。
    (define (plan-save-extension-factory)
      (make-extension-component-factory "plan-save"
        :source "plan-save"
        :make
        (lambda (args done)
          (let ((markdown (if (pair? args) (car args) ""))
                (cwd
                  (if (and (pair? args) (pair? (cdr args))) (cadr args) ".")
                ) ;cwd
               ) ;
            (make-plan-save-extension-component markdown cwd done)
          ) ;let
        ) ;lambda
      ) ;make-extension-component-factory
    ) ;define
  ) ;begin
) ;define-library
