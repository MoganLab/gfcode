;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode app cli)
  (import (scheme base)
    (scheme process-context)
    (scheme eval)
    (gfcode app cli help)
    (gfcode app version)
    (liii gfsh state)
    (liii pi code core extensions discovery)
  ) ;import
  (export main display-pi-help read-all-stdin run-goldpi run-pi)
  (begin

    (define (strip-command-prefix args)
      (if (null? args)
        '()
        (let loop
          ((rest (cdr args)))
          (cond ((null? rest) '())
                ((or (string=? (car rest) "pi")
                   (and (>= (string-length (car rest)) 3)
                     (string=?
                       (substring (car rest)
                         (- (string-length (car rest)) 3)
                         (string-length (car rest))
                       ) ;substring
                       "/gf"
                     ) ;string=?
                   ) ;and
                 ) ;or
                 (cdr rest)
                ) ;
                (else (loop (cdr rest)))
          ) ;cond
        ) ;let
      ) ;if
    ) ;define

    (define (main-binding name)
      (eval name (environment '(gfcode app cli impl)))
    ) ;define

    (define (read-all-stdin)
     ((main-binding 'read-all-stdin))
    ) ;define

    (define (run-pi raw-args)
      ;; Windows 启动补全：TMP 缺失或为空时用真实临时目录路径设置，
      ;; 使后续 $TMP 展开、Guard @tmpdir 与子进程继承一致。
      (sh-ensure-tmp!)
      ;; --version：在扩展加载之前短路，直接打印版本并退出。
      (when (member "--version" raw-args)
        (display (string-append "v" (pi-version) "\n"))
        (exit 0)
      ) ;when
      ;; --no-guard：在扩展加载/解析之前置位，discovery 过滤掉 guard 扩展，
      ;; 不注册 tool_call 监听器，所有 guard 规则随之失效。
      (when (member "--no-guard" raw-args)
        (pi-disable-guard!)
      ) ;when
      ;; 统一走 impl 入口：--help 也先加载扩展 registry，
      ;; 使外部插件注册的 flags / commands 出现在帮助中。
      ((main-binding 'run-pi) raw-args)
    ) ;define

    (define run-goldpi run-pi)

    (define (main)
      (exit (run-pi (command-line)))
    ) ;define

  ) ;begin
) ;define-library
