;; pi-execute-grep
;; grep 工具的执行入口：解析参数、收集候选文件并扫描匹配。
;;
;; 语法
;; ----
;; (pi-execute-grep args :timeout sec :cwd dir)
;;
;; 参数
;; ----
;; args : list?，command 参数 alist：pattern 必填，path/glob/ignoreCase/
;;       literal/limit/context 可选。
;; :timeout : number?，可选，默认 600。
;; :cwd : string?，可选，默认当前目录。
;;
;; 返回值
;; ----
;; string?。无匹配返回 "No matches found"；有匹配返回格式化文本；
;; :timed-out? 为 #t 时抛 "Command timed out" 错误；
;; pattern 非字符串抛 "pattern must be a string" 错误；
;; path 不存在抛 "Path not found: ..." 错误。

(import (liii check) (liii path) (liii string) (liii pi code core tools grep))

(check-set-mode! 'report-failed)

(let* ((test-base (path-join (path-temp-dir) "pi-test-execute-grep"))
       (test-f (path-join test-base "a.txt"))
      ) ;
  (path-mkdir test-base :parents #t :exist-ok #t)
  (path-write-text test-f "alpha\nbeta\ngamma\n")
  ;; 1. 正常匹配返回包含命中行的文本
  (let* ((args (list (cons "pattern" "beta") (cons "path" (path->string test-f))))
         (result (pi-execute-grep args))
        ) ;
    (check-true (string-contains? result "beta"))
    (check-true (string-contains? result "a.txt"))
  ) ;let*
  ;; 2. 无匹配返回 No matches found
  (let* ((args (list (cons "pattern" "zzz") (cons "path" (path->string test-f)))))
    (check (pi-execute-grep args) => "No matches found")
  ) ;let*
  ;; 3. path 不存在抛错
  (check-catch 'error
    (pi-execute-grep (list (cons "pattern" "x") (cons "path" "no/such/path")))
  ) ;check-catch
  (delete-file (path->string test-f))
  (path-rmdir test-base)
) ;let*

;; pattern 非字符串抛错
(check-catch 'error (pi-execute-grep '((path . "."))))
;; :timed-out? #t 抛超时错误
(check-catch 'error (pi-execute-grep '(("pattern" . "x")) :timed-out? #t))

(check-report)
