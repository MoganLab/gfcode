;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the Apache License, Version 2.0 (the "License");
;; you may not use this file except in compliance with the License.
;; You may obtain a copy of the License at
;;
;; http://www.apache.org/licenses/LICENSE-2.0
;;
;; Unless required by applicable law or agreed to in writing, software
;; distributed under the License is distributed on an "AS IS" BASIS,
;; WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
;; See the License for the specific language governing permissions and limitations
;; under the License.
;;

;; 重定向作用域栈（共享 fd 语义）：从 eval.scm 抽出的重定向作用域簇。
;;
;; 重定向作用域栈（最内层在前）：每帧登记本层重定向节点引入的文件目标
;; 及其是否已落盘。bash 里 { A; B; } 2> f 在重定向建立时就打开（截断）
;; 目标，整组共享同一个已打开的 fd；而 gfsh 逐条命令独立派生——若每条都
;; 按 2> 的截断模式重新打开同一文件，后一条会抹掉前一条的输出（顺序相关
;; 异常）。故在作用域入口按模式预置目标，并记下已落盘的目标，其后的同目标
;; 命令改用追加模式。
;; 查找只认「声明该目标的最内层帧」，故命令自带的重定向会遮蔽外层同目标，
;; 与 bash「靠后写的重定向独立生效」一致。

(define-library (liii gfsh redirect-scope)
  (import (scheme base)
    (srfi srfi-1)
    (liii path)
    (liii gfsh opts)
    (liii gfsh redirect-entry)
    (liii gfsh builtin)
  ) ;import
  (export redirect-scope-targets call-with-redirect-frame
    redirect-target-written? note-redirect-target! scope-stream-opts
    builtin-scope-opts opts-file-targets opts-force-append
  ) ;export
  (begin

    (define %redirect-frames '())

    ;; 本层重定向引入的文件目标及是否覆盖写（> / 2> 为 truncate，>> 为 append）。
    (define (redirect-scope-targets opts)
      (let loop
        ((rem opts) (acc '()))
        (cond
         ((or (null? rem) (null? (cdr rem))) (reverse acc))
         ((and (opts-mode-key (car rem)) (string? (cadr rem)))
          (loop (cddr rem)
            (cons
              (make-redirect-entry (cadr rem)
                (not
                  (eq? (opts-ref opts (opts-mode-key (car rem))) 'append)
                ) ;not
              ) ;make-redirect-entry
              acc
            ) ;cons
          ) ;loop
         ) ;
         (else (loop (cddr rem) acc))
        ) ;cond
      ) ;let
    ) ;define

    (define (call-with-redirect-frame targets thunk)
      (let ((saved %redirect-frames))
        (dynamic-wind
          (lambda ()
            ;; 覆盖写目标在重定向建立时即截断（bash 在此刻打开 fd），
            ;; 组内后续命令一律追加，整组内容不互相覆盖。
            (for-each
              (lambda (t)
                (when (redirect-entry-written? t)
                  (path-write-text (redirect-entry-target t) "")
                ) ;when
              ) ;lambda
              targets
            ) ;for-each
            ;; record 实例直接共享：note-redirect-target! 就地修改字段，
            ;; 与原点对 set-cdr! 同为就地修改；唯一调用点不复用 targets，
            ;; 无需像原 map 转存那样隔离。
            (set! %redirect-frames (cons targets %redirect-frames))
          ) ;lambda
          thunk
          (lambda () (set! %redirect-frames saved))
        ) ;dynamic-wind
      ) ;let
    ) ;define

    ;; 目标在当前作用域内是否已落盘（只看声明它的最内层帧）。
    (define (redirect-target-written? target)
      (let loop
        ((frames %redirect-frames))
        (and (pair? frames)
          (let ((entry
                  (find (lambda (e) (equal? (redirect-entry-target e) target)) (car frames))
                ) ;entry
               ) ;
            (if entry (redirect-entry-written? entry) (loop (cdr frames)))
          ) ;let
        ) ;and
      ) ;let
    ) ;define

    ;; 登记目标已落盘（同样只标记声明它的最内层帧）。
    (define (note-redirect-target! target)
      (let loop
        ((frames %redirect-frames))
        (when (pair? frames)
          (let ((entry
                  (find (lambda (e) (equal? (redirect-entry-target e) target)) (car frames))
                ) ;entry
               ) ;
            (if entry (redirect-entry-written?-set! entry #t) (loop (cdr frames)))
          ) ;let
        ) ;when
      ) ;let
    ) ;define

    (define (note-opts-targets! opts)
      (for-each note-redirect-target! (opts-file-targets opts))
    ) ;define

    ;; opts 中当前作用域已落盘的文件目标改追加模式（共享 fd 语义）。
    ;; 其余选项原样透传，不做合并或剔除；逐对 append 保序累加，末尾直接返回
    ;; acc（若再 reverse 会把 key/value 倒位，产出底层认不出的坏 plist）。
    (define (opts-append-written opts)
      (let loop
        ((rem opts) (acc '()))
        (cond
         ((or (null? rem) (null? (cdr rem))) acc)
         ((and (opts-mode-key (car rem))
            (string? (cadr rem))
            (redirect-target-written? (cadr rem))
          ) ;and
          (loop (cddr rem)
            (append acc (list (car rem) (cadr rem) (opts-mode-key (car rem)) 'append))
          ) ;loop
         ) ;
         (else
           (loop (cddr rem) (append acc (list (car rem) (cadr rem))))
         ) ;else
        ) ;cond
      ) ;let
    ) ;define

    ;; 子进程派生前按作用域调整流选项，并登记本次实际落盘的目标。
    (define (scope-stream-opts opts)
      (let ((adjusted (opts-append-written opts)))
        (note-opts-targets! adjusted)
        adjusted
      ) ;let
    ) ;define

    ;; 内建命令只有 :stdout 会真正打开文件（且仅在没有共享输出端口时）；
    ;; 内建错误信息直接写 *stderr*，不经 :stderr 重定向，故不登记 stderr 目标。
    (define (builtin-scope-opts opts)
      (if (current-builtin-output-port)
        opts
        (let ((adjusted (opts-append-written opts)))
          (let ((out (opts-ref adjusted :stdout)))
            (when (string? out)
              (note-redirect-target! out)
            ) ;when
          ) ;let
          adjusted
        ) ;let
      ) ;if
    ) ;define

    ;; opts 里指向文件的流目标（符号目标如 'stdout/'discard/'tee 不落盘）。
    (define (opts-file-targets opts)
      (let loop
        ((rem opts) (acc '()))
        (cond
         ((or (null? rem) (null? (cdr rem))) acc)
         ((and (opts-mode-key (car rem)) (string? (cadr rem)))
          (loop (cddr rem) (cons (cadr rem) acc))
         ) ;
         (else (loop (cddr rem) acc))
        ) ;cond
      ) ;let
    ) ;define

    ;; 把 opts 里指向文件的流选项改为追加模式。
    ;; 管道各级依次独立派生，bash 里整条管道共享同一个已打开的 fd；
    ;; 若每级都按 2> 的截断模式打开同一文件，后一级会抹掉前一级的 stderr。
    (define (opts-force-append opts)
      (let loop
        ((rem opts) (acc '()))
        (cond
         ((or (null? rem) (null? (cdr rem))) acc)
         ((and (opts-mode-key (car rem)) (string? (cadr rem)))
          (loop (cddr rem)
            (append acc (list (car rem) (cadr rem) (opts-mode-key (car rem)) 'append))
          ) ;loop
         ) ;
         ((opts-mode-key (car rem)) (loop (cddr rem) acc))
         (else
           (loop (cddr rem) (append acc (list (car rem) (cadr rem))))
         ) ;else
        ) ;cond
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
