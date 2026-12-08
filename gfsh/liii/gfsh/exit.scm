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
;; See the License for the specific language governing permissions and
;; limitations under the License.
;;

;; gfsh `exit` 内建命令实现：以异常实现非局部跳转。
;; `exit` 是 shell builtin：从命令树任意嵌套深度立即终止当前 shell
;; 边界，把退出码带回，后续命令一律不执行（与 bash 语义一致）。
;; 子 shell (( ... )) 与命令替换 $(...) 在本进程求值时各自捕获该异常，
;; 隔离 exit，与 bash 子 shell 不外泄的语义对齐。
;;
;; 异常载体 (error 'gfsh-exit code) 的 irritants 为 (code)，
;; 故边界捕获处用 (car (cadr handler-args)) 取退出码。
;; 参数语义（实测 bash 一致）：
;;   exit          → 退出码 0（不实现"取上一条退出码"）
;;   exit N        → 退出码 N mod 256（256→0、-1→255）
;;   exit abc      → stderr 报 "exit: abc: numeric argument required"，退出码 2

(define-library (liii gfsh exit)
  (import (scheme base) (scheme write) (scheme char) (liii gfsh builtin))
  (export eval-exit call-with-exit-boundary gfsh-exit-code)
  (begin

    ;; 抛出 gfsh-exit 异常携带退出码；不在本函数返回。
    ;; 空参数默认 0；多参数 bash 只用第一个；非数字报错退出码 2。
    (define (eval-exit args)
      (cond ((null? args) (error 'gfsh-exit 0))
            (else
              (let ((arg (car args)))
                (cond
                 ((string->number arg) => (lambda (n) (error 'gfsh-exit (modulo n 256))))
                 (else (sh-error-display (string-append "gfsh: exit: " arg ": numeric argument required")
                       ) ;sh-error-display
                   (error 'gfsh-exit 2)
                 ) ;else
                ) ;cond
              ) ;let
            ) ;else
      ) ;cond
    ) ;define

    ;; 从 gfsh-exit 异常的 handler 参数中取出退出码。
    ;; s7 catch handler 收到 (tag irritants)，irritants 为 (code)，
    ;; 故退出码是 (car (cadr handler-args))。
    (define (gfsh-exit-code handler-args)
      (car (cadr handler-args))
    ) ;define

    ;; shell 边界：捕获 gfsh-exit，返回其携带的退出码。
    ;; 未触发 exit 时返回 thunk 的退出码。
    ;; 子 shell / 命令替换 / 顶层脚本各自包一层即可隔离或传播。
    (define (call-with-exit-boundary thunk)
      (catch 'gfsh-exit thunk (lambda args (gfsh-exit-code args)))
    ) ;define

  ) ;begin
) ;define-library
