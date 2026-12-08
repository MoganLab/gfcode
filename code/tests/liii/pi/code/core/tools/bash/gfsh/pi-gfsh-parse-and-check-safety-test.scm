;; pi-gfsh-parse-and-check-safety
;; 静态解析 bash 命令文本为 sh-stem AST 并执行安全沙箱审查
;;
;; 语法
;; ----
;; (pi-gfsh-parse-and-check-safety command)
;;
;; 参数
;; ----
;; command : string?，待审查的 bash 命令文本
;;
;; 返回值
;; ------
;; pair?，形如 (cons 'ok stem)、(cons 'parse-error msg) 或 (cons 'exec-error msg)

(import (scheme base)
  (liii check)
  (liii string)
  (liii pi code core tools bash gfsh)
) ;import

(check-set-mode! 'report-failed)

;; 1. 正常语法且通过安全审查
(let ((res (pi-gfsh-parse-and-check-safety "echo hello")))
  (check-true (pair? res))
  (check (car res) => 'ok)
  (check (cadr res) => 'echo)
) ;let

;; 2. 语法解析出错
(let ((res (pi-gfsh-parse-and-check-safety "for")))
  (check-true (pair? res))
  (check (car res) => 'parse-error)
  (check-true (string-contains? (cdr res) "缺少循环变量"))
) ;let

;; 3. 安全沙箱拦截危险命令
(let ((res (pi-gfsh-parse-and-check-safety "rm -rf /tmp/test")))
  (check-true (pair? res))
  (check (car res) => 'exec-error)
  (check-true (string-contains? (cdr res) "strictly prohibited"))
) ;let

;; 4. 函数定义不支持：parse-error 且消息明确说明不支持函数定义
(let ((res (pi-gfsh-parse-and-check-safety "demo() { echo hi; }")))
  (check-true (pair? res))
  (check (car res) => 'parse-error)
  (check-true (string-contains? (cdr res) "function definition is not supported"))
) ;let
(let ((res (pi-gfsh-parse-and-check-safety "function demo { echo hi; }")))
  (check-true (pair? res))
  (check (car res) => 'parse-error)
  (check-true (string-contains? (cdr res) "function definition is not supported"))
) ;let

(check-report)
