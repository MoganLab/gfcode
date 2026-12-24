;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; bash 编排层：! 命令的卡片上屏、!! 排除与上下文注入（对齐 pi
;; handleBashCommand / recordBashResult），从 app.scm 拆出以控制单文件行数
(define-library (gfcode app interactive app-bash)
  (export pi-app-run-bash! pi-app-bash-running? pi-app-toggle-tool-output!
    %pi-app-record-bash! %pi-app-show-status!
  ) ;export
  (import (scheme base)
    (liii go)
    (liii list)
    (liii tui)
    (gfcode app interactive state)
    (gfcode app interactive render)
    (gfcode app interactive bash)
    (gfcode app interactive views)
    (gfcode app interactive status-card)
    (liii pi ai log)
  ) ;import
  (begin

    (define (%bash-opts-excluded? opts)
      (cond ((null? opts) #f)
            ((and (eq? (car opts) :excluded?) (pair? (cdr opts))) (cadr opts))
            (else (%bash-opts-excluded? (cddr opts)))
      ) ;cond
    ) ;define

    (define (%pi-app-record-bash! app command text code excluded?)
      (unless excluded?
        (let ((sink (%pi-app-record-sink app)))
          (when (procedure? sink)
            (let ((ok
                    (catch #t
                      (lambda () (sink command text code))
                      (lambda (tag . args)
                        (pi-log-error! (string-append "bash_record sink failed: " (object->string (cons tag args)))
                        ) ;pi-log-error!
                        #f
                      ) ;lambda
                    ) ;catch
                  ) ;ok
                 ) ;
              (unless ok
                (%pi-app-show-status! app
                  (string-append "Failed to record bash result for context: " command)
                ) ;%pi-app-show-status!
                (pi-app-render! app)
              ) ;unless
            ) ;let
          ) ;when
        ) ;let
      ) ;unless
      #t
    ) ;define

    (define (pi-app-bash-running? app)
      (let loop
        ((lst (%pi-app-bash-cards app)))
        (cond ((null? lst) #f)
              ((bash-card-running? (cdar lst)) #t)
              (else (loop (cdr lst)))
        ) ;cond
      ) ;let
    ) ;define

    (define (pi-app-run-bash! app command . opts)
      (let* ((excluded? (%bash-opts-excluded? opts))
             (ed (pi-app-editor app))
             (cards (%pi-app-bash-cards app))
             (id (+ 1 (length cards)))
             (card (make-bash-card command
                     :expanded? (pi-app-tools-expanded? app)
                     :excluded? excluded?
                   ) ;make-bash-card
             ) ;card
            ) ;
        (editor-set-text! ed "")
        (%pi-app-bash-cards-set! app (cons (cons id card) cards))
        (container-add! (%pi-app-chat app) card)
        (pi-app-render! app)
        (let ((handler (%pi-app-bash-handler app)))
          (if handler
            (let-values (((text code) (handler command)))
              (bash-card-set-output! card text)
              (bash-card-set-complete! card code)
              (pi-app-render! app)
              (%pi-app-record-bash! app command text code excluded?)
            ) ;let-values
            (let ((sent?
                    (catch #t
                      (lambda ()
                        (chan-send! (pi-app-bash-jobs-chan app) (list id command excluded?) 1000)
                      ) ;lambda
                      (lambda (tag . args)
                        (pi-log-error! (string-append "bash job send failed: " (symbol->string tag)))
                        #f
                      ) ;lambda
                    ) ;catch
                  ) ;sent?
                 ) ;
              (if sent?
                #t
                (begin
                  (bash-card-set-output! card "Failed to start bash command: job dispatch failed")
                  (bash-card-set-complete! card 1)
                  (%pi-app-show-status! app
                    (string-append "Failed to start bash command: " command)
                  ) ;%pi-app-show-status!
                  (pi-app-render! app)
                  #f
                ) ;begin
              ) ;if
            ) ;let
          ) ;if
        ) ;let
      ) ;let*
    ) ;define

    (define (%pi-app-show-status! app message)
      (let ((existing (find status-card? (container-children (%pi-app-chat app)))))
        (if existing
          (status-card-set-message! existing message)
          (container-add! (%pi-app-chat app) (make-status-card message))
        ) ;if
      ) ;let
    ) ;define

    (define (pi-app-toggle-tool-output! app)
      (let ((next (not (pi-app-tools-expanded? app))))
        (if (eq? next (pi-app-tools-expanded? app))
          next
          (begin
            (%pi-app-tools-expanded?-set! app next)
            (for-each (lambda (child)
                        (when (bash-card-component? child)
                          (bash-card-set-expanded! child next)
                        ) ;when
                        (when (tool-card-component? child)
                          (tool-card-set-expanded! child next)
                        ) ;when
                        (when (skill-card-component? child)
                          (skill-card-set-expanded! child next)
                        ) ;when
                      ) ;lambda
              (container-children (%pi-app-chat app))
            ) ;for-each
            (%pi-app-show-status! app
              (string-append "Tool output: " (if next "expanded" "collapsed"))
            ) ;%pi-app-show-status!
            next
          ) ;begin
        ) ;if
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
