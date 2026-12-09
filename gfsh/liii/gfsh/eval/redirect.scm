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

;; 节点 → 流选项的纯映射：从 eval.scm 抽出的重定向映射簇。
;;
;; 单条重定向 → 底层 I/O opts（> >> 2> 2>&1 < <<），eval-redirect 与管道成员
;; 共用同一套映射，保证两处语义一致。目标展开经 sh-expand-arg，回调由调用方
;; 传入（ev = sh-stem-eval），避免本模块反向依赖 eval/expand 形成环。

(define-library (liii gfsh eval redirect)
  (import (scheme base)
    (scheme char)
    (liii os)
    (liii string)
    (liii gfsh state)
    (liii gfsh opts)
  ) ;import
  (export redirect-node? unwrap-redirects pipe-member-redirect-opts
    redirect-opts sh-special-form?
  ) ;export
  (begin

    ;; 重定向包裹节点？bash 文法里管道成员只能是简单命令，故这些
    ;; 节点的第三个元素就是被包裹的命令。
    (define (redirect-node? node)
      (and (pair? node)
        (memq (car node) '(sh-out sh-append sh-err sh-in))
        (pair? (cdr node))
        (pair? (cddr node))
      ) ;and
    ) ;define

    ;; 剥掉外层的重定向包裹，取出真正要执行的命令节点。
    (define (unwrap-redirects node)
      (if (redirect-node? node) (unwrap-redirects (caddr node)) node)
    ) ;define

    ;; 重定向节点 → 底层流选项。空设备（/dev/null、NUL）映射来的
    ;; 'discard 对 stdout/stderr 直接可用，stdin 则用底层的 'null。
    (define (stream-opt key target)
      (if (and (eq? target 'discard) (eq? key :stdin))
        (list :stdin 'null)
        (list key target)
      ) ;if
    ) ;define

    ;; 重定向目标先展开（> $OUT 里的 sh-ref/sh-concat）再交给底层；
    ;; 特殊目标（'stdout、(quote stdout)、(sh-heredoc ...)）保留原样。
    ;; cmd-subst 由调用方传入（命令替换函数，即 (lambda (c) (eval-cmd-for-output c sh-stem-eval))），
    ;; 避免本模块反向依赖 eval/expand。
    (define (expand-redirect-target target cmd-subst)
      (cond ((symbol? target) target)
            ((and (pair? target) (memq (car target) ''sh-heredoc)) target)
            ((or (string? target) (pair? target)) (sh-expand-arg target cmd-subst))
            (else (error 'value-error "gfsh: 非法重定向目标" target))
      ) ;cond
    ) ;define

    ;; Windows 没有 /dev/null 设备文件：按字面路径落盘会在 cwd 下
    ;; 误建 dev/null（或 .\dev\null）垃圾文件，映射为底层 'discard。
    ;; Unix 上保留真实设备路径；NUL 仅在 Windows 识别（大小写不敏感），
    ;; 避免吞掉 Unix 上名为 NUL 的普通文件。
    (define (null-device-target? target)
      (and (string? target)
        (let ((t (string-downcase target)))
          (cond ((os-windows?)
                 (or (string=? t "/dev/null") (string=? t "nul") (string=? t "\\dev\\null"))
                ) ;
                (else (string=? t "/dev/null"))
          ) ;cond
        ) ;let
      ) ;and
    ) ;define

    ;; 单条重定向折算为底层 I/O opts，eval-redirect 与管道成员共用同一套
    ;; 映射（> >> 2> 2>&1 < <<），保证两处语义一致。
    ;; cmd-subst 由调用方传入（命令替换函数）。
    (define (redirect-opts op raw-target cmd-subst)
      (let* ((expanded (expand-redirect-target raw-target cmd-subst))
             (target (if (null-device-target? expanded) 'discard expanded))
            ) ;
        ;; Windows 上 MSYS 风格路径（/c/... /tmp/...）交给 Windows API
        ;; 会出错或误落到 cwd 下相对路径（如 ./c/...），在重定向里
        ;; 会误建垃圾目录。此处统一拦截报错，提示用户改用 Windows 风格。
        ;; 'discard（/dev/null 映射）、'stdout、heredoc 等非字符串目标不受影响。
        (when (sh-msys-drive-path? target)
          (error 'value-error
            (string-append "gfsh: redirect target does not support MSYS-style path: \""
              target
              "\"; please use Windows style, e.g. \""
              (sh-msys-suggest target)
              "\""
            ) ;string-append
          ) ;error
        ) ;when
        (case op
          ;; 模式显式写出（而非依赖底层缺省），使同 fd 覆盖时能整组替换。
          ((sh-out) (append (stream-opt :stdout target) (list :stdout-mode 'truncate)))
          ((sh-append) (append (stream-opt :stdout target) (list :stdout-mode 'append)))
          ((sh-err)
           (if (or (eq? target 'stdout) (equal? target ''stdout))
             (list :stderr 'stdout)
             (append (stream-opt :stderr target) (list :stderr-mode 'truncate))
           ) ;if
          ) ;
          ((sh-in)
           (if (and (pair? target) (eq? (car target) 'sh-heredoc))
             (list :input (cadr target))
             (stream-opt :stdin target)
           ) ;if
          ) ;
        ) ;case
      ) ;let*
    ) ;define

    ;; 按 fd 覆盖合并重定向 opts：base（外层/bash 里靠后写的）优先，
    ;; 同 fd 的 fallback（内层）主选项与模式选项整组不生效，与 bash 一致。
    (define (merge-redirect-opts base fallback)
      (let loop
        ((rem fallback) (acc base))
        (cond
         ((or (null? rem) (null? (cdr rem))) acc)
         ((opts-has? base (or (opts-mode-key (car rem)) (car rem)))
          (loop (cddr rem) acc)
         ) ;
         (else
           (loop (cddr rem) (append acc (list (car rem) (cadr rem))))
         ) ;else
        ) ;cond
      ) ;let
    ) ;define

    ;; 收集成员自带的重定向 opts（> >> 2> 2>&1 < <<）。
    ;; 不同 fd（如 2> e > o）互不冲突，opts key 天然不重叠；同 fd 重复时
    ;; 外层（bash 里靠后写的）整组覆盖内层，连带 :stdout-mode 等
    ;; 模式选项一起替换，不会留下内层的 append 模式。
    ;; cmd-subst 由调用方传入（命令替换函数）。
    (define (pipe-member-redirect-opts node cmd-subst)
      (if (redirect-node? node)
        (merge-redirect-opts (redirect-opts (car node) (cadr node) cmd-subst)
          (pipe-member-redirect-opts (caddr node) cmd-subst)
        ) ;merge-redirect-opts
        '()
      ) ;if
    ) ;define

    ;; command 也列入本表：管道成员与后台任务需整节点序列化后交给 gf sh
    ;; 子进程（见 pipe-member->stage / eval-bg），不能直接当外部命令派生。
    (define (sh-special-form? sym)
      (memq sym
        '(sh-and sh-or sh-seq sh-not sh-if sh-pipe sh-bg sh-set sh-for sh-out
           sh-append sh-err sh-in sh-group gfsh env noop command)
      ) ;memq
    ) ;define

  ) ;begin
) ;define-library
