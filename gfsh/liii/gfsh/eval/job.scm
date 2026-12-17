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

;; 后台任务：从 eval.scm 抽出的后台簇。
;;
;; sh-bg：简单命令直接异步派生；组合子（spec 4.4 的 A && B &）序列化为 stem
;; 交给 gf sh 子进程整体后台执行。宿主进程登记在后台进程表中，立即返回 0，
;; 不阻塞等待；进程生命周期由宿主统一管理（每次派生前回收已结束进程）。
;; ev 由调用方传入（公开 sh-stem-eval），展开参数时作为回调。

(define-library (liii gfsh eval job)
  (import (scheme base)
    (scheme write)
    (srfi srfi-1)
    (liii string)
    (liii subprocess)
    (liii gfsh stem)
    (liii gfsh state)
    (liii gfsh resolve)
    (liii gfsh builtin rm)
    (liii gfsh eval expand)
    (liii gfsh eval redirect)
    (liii gfsh eval bg-log)
  ) ;import
  (export eval-bg)
  (begin

    ;; 后台进程表：每次派生前回收已结束进程并 close 释放句柄，
    ;; 避免僵尸进程累积（spec 4.4 宿主统一管理生命周期）。
    (define *bg-processes* '())

    (define (reap-bg-processes!)
      (set! *bg-processes*
        (filter
          (lambda (p) (if (process-poll p) (begin (process-close p) #f) #t))
          *bg-processes*
        ) ;filter
      ) ;set!
    ) ;define

    ;; sh-bg：简单命令直接异步派生；组合子（spec 4.4 的 A && B &）
    ;; 序列化为 stem 交给 gf sh 子进程整体后台执行，不再展开阶段崩溃。
    ;; ev 为公开 sh-stem-eval，展开参数时作为回调。
    (define (eval-bg cmd opts ev)
      (reap-bg-processes!)
      (let ((full-cmd
              (cond
               ((and (pair? cmd) (eq? (car cmd) 'rm))
                (rm-worker-command (expand-arg-list (cdr cmd) ev))
               ) ;
               ((and (pair? cmd) (symbol? (car cmd)) (not (sh-special-form? (car cmd))))
                (cons (sh-resolve-command-head (symbol->string (car cmd)))
                  (expand-arg-list (cdr cmd) ev)
                ) ;cons
               ) ;
               ;; ~/bin/tool 等波浪号命令头：展开后按外部命令异步派生。
               ((and (pair? cmd) (sh-tilde-head? (car cmd)))
                (cons (sh-expand-command-head (car cmd) (lambda (c) (eval-cmd-for-output c ev)))
                  (expand-arg-list (cdr cmd) ev)
                ) ;cons
               ) ;
               ((and (pair? cmd) (sh-special-form? (car cmd)))
                (list "gf" "sh" (with-output-to-string (lambda () (write cmd))))
               ) ;
               (else (error 'value-error "gfsh: sh-bg 操作数必须是命令节点" cmd))
              ) ;cond
            ) ;full-cmd
           ) ;
        ;; 日志落盘 ~/.gf/shell/jobs/<YYYYMMDD>/<pid>.log，与调用管道脱钩。
        ;; pid 预知：先无重定向 spawn 取 pid，分配日志后 terminate+close，
        ;; 再以日志重定向重新派生（短暂双启动窗口是 PR-1 的已知限制，
        ;; 待 process-spawn 支持预知 pid 后消除）。落盘不可用时降级 discard；
        ;; 登记写 session 目录的 jobs.json，供会话退出清理与手动入口使用；
        ;; 登记不依赖日志是否落盘成功（log 为 #f 时 log 列记 JSON false）。
        ;; 两次派生均 :detached #t：进程生命周期与宿主脱钩（GC 析构只释放
        ;; 句柄不连坐；Windows 不建 Job 并以 CREATE_BREAKAWAY_FROM_JOB 逃出
        ;; 外层 Job），跨多次 bash 工具调用存活；回收通道是会话退出时按
        ;; jobs.json 登记的 pid 显式 process-kill-tree。
        (let* ((probe (process-spawn full-cmd
                        :detached #t
                        :stdin    'null
                        :stdout   'discard
                        :stderr   'discard
                      ) ;process-spawn
               ) ;probe
               (pid (process-pid probe))
               (log (bg-alloc-log pid))
              ) ;
          (process-terminate probe)
          (process-close probe)
          (let ((proc (if log
                        (process-spawn full-cmd :detached #t :stdin 'null :stdout log :stderr 'stdout)
                        (process-spawn full-cmd
                          :detached #t
                          :stdin    'null
                          :stdout   'discard
                          :stderr   'discard
                        ) ;process-spawn
                      ) ;if
                ) ;proc
               ) ;
            (set! *bg-processes* (cons proc *bg-processes*))
            ;; 登记与日志落盘解耦：日志不可用（log 为 #f）时仍须登记，
            ;; 否则进程照常 detached 派生却无人跟踪，会话退出清理与手动
            ;; 入口都找不到它 —— 正是登记表要防止的孤儿场景。
            ;; 可读命令名：原始 stem 经 sh-stem->bash 逆向为 bash 文本
            ;; （组合子不暴露 gf sh + write 序列化，rm 不暴露 worker 命令）；
            ;; 逆向失败时降级为实际 argv 空格连接。
            (let ((cmd-text (guard (e (#t (string-join full-cmd " "))) (sh-stem->bash cmd))))
              (bg-register-job! (process-pid proc) full-cmd log cmd-text)
            ) ;let
            (display (string-append "[bg] pid="
                       (number->string (process-pid proc))
                       (if log (string-append " log=" log) "")
                       "\n"
                     ) ;string-append
              *stderr*
            ) ;display
            0
          ) ;let
        ) ;let*
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
