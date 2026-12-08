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

;; opts plist 纯工具：从 eval.scm 抽出的无内部依赖簇，对 opts plist
;; （偶数长度、key 与 value 交替的关联表）做取值/查询/子集/合并/模式映射。
;; 作为拆分流程的验证点：零内部依赖，可独立测试。

(define-library (liii gfsh opts)
  (import (scheme base) (liii os))
  (export opts-ref opts-has? filter-opts merge-opts opts-mode-key
    default-timeout inherit-unspecified-streams
  ) ;export
  (begin

    ;; 查询 opts plist 中某 key 的值，未声明返回 #f。
    (define (opts-ref opts key)
      (let loop
        ((rem opts))
        (cond
         ((or (null? rem) (null? (cdr rem))) #f)
         ((eq? (car rem) key) (cadr rem))
         (else (loop (cddr rem)))
        ) ;cond
      ) ;let
    ) ;define

    ;; 检查 opts plist 中是否已声明某 key。
    (define (opts-has? opts key)
      (let loop
        ((rem opts))
        (and (pair? rem) (pair? (cdr rem)) (or (eq? (car rem) key) (loop (cddr rem))))
      ) ;let
    ) ;define

    ;; 取 opts plist 中指定 key 的子集（保持原顺序）。
    (define (filter-opts opts keys)
      (let loop
        ((rem opts) (acc '()))
        (cond
         ((or (null? rem) (null? (cdr rem))) (reverse acc))
         ((memq (car rem) keys) (loop (cddr rem) (cons (cadr rem) (cons (car rem) acc))))
         (else (loop (cddr rem) acc))
        ) ;cond
      ) ;let
    ) ;define

    ;; opts plist 按键覆盖合并（base 优先，fallback 补缺），保持 base 顺序。
    ;; 底层 %keyword-value 取首个 key，故不能直接 append 两份 opts：
    ;; 内层的 :stdout-mode 'append 会串到外层的覆盖写上（bash 里同一 fd
    ;; 靠后写的重定向生效，AST 里靠后写的在外层）。
    (define (merge-opts base fallback)
      (let loop
        ((rem fallback) (acc base))
        (cond
         ((or (null? rem) (null? (cdr rem))) acc)
         ((opts-has? base (car rem)) (loop (cddr rem) acc))
         (else
           (loop (cddr rem) (append acc (list (car rem) (cadr rem))))
         ) ;else
        ) ;cond
      ) ;let
    ) ;define

    ;; 重定向的主选项 → 模式选项。模式必须跟随主选项一起覆盖，
    ;; 否则内层的 :stdout-mode 'append 会串到外层的覆盖写上。
    (define (opts-mode-key key)
      (cond ((eq? key :stdout) :stdout-mode)
            ((eq? key :stderr) :stderr-mode)
            (else #f)
      ) ;cond
    ) ;define

    ;; 默认子进程超时（秒）：防止外部命令挂起永久阻塞 Agent 后端。
    ;; 可用 GFSH_TIMEOUT 环境变量覆盖；opts 已声明 :timeout 时不叠加。
    (define (default-timeout)
      (let ((v (getenv "GFSH_TIMEOUT")))
        (if (and v (string->number v)) (string->number v) 3600)
      ) ;let
    ) ;define

    ;; 未显式指定的流补 'inherit，对齐 run 的缺省（run 重建 opts 时会给未指定
    ;; 的 stdout/stderr 补 'inherit；%run-values 的缺省是 'capture，直接换用会
    ;; 把另一路输出吞掉）。
    (define (inherit-unspecified-streams opts)
      (append opts
        (if (opts-has? opts :stdout) '() (list :stdout 'inherit))
        (if (opts-has? opts :stderr) '() (list :stderr 'inherit))
      ) ;append
    ) ;define

  ) ;begin
) ;define-library
