;; path-completion-items
;; 单层目录候选。
;; 语法
;; ----
;; (path-completion-items cwd home query)
;; 参数
;; ----
;; cwd、home、query 为目录及用户输入字符串。
;; 返回值
;; ----
;; 候选关联表列表；无法读取时为空。
(import (scheme base)
  (only (liii subprocess) run)
  (liii check)
  (liii os)
  (liii path)
  (liii tempfile)
  (gfcode app interactive path-completion)
) ;import
(check-set-mode! 'report-failed)
(with-temp-dir
  (lambda (root)
    (define (local s)
      (path->string (path-join root s))
    ) ;define
    (define (names q)
      (map (lambda (i) (cdr (assoc 'value i))) (path-completion-items root root q))
    ) ;define
    (for-each (lambda (s) (mkdir (local s)))
      '("src" "src/ui" "src/Map" "src/中文 空格")
    ) ;for-each
    (for-each (lambda (s) (path-write-text (local s) ""))
      '("src/main.scm" "src/ui/editor.scm" "src/.hidden")
    ) ;for-each
    (check (names "src/ma") => '("src/Map" "src/main.scm"))
    (check (names "src/edi") => '())
    (check (names "src/中") => '("src/中文 空格"))
    (check (names "./src/.") => '("./src/.hidden"))
    (check (names "~/src/../src/mai") => '("~/src/../src/main.scm"))
    (check (names (local "src/mai")) => (list (local "src/main.scm")))
    (check (names "absent/") => '())
    (unless (os-windows?)
      (check (run "ln -s ui src/link" :cwd root :timeout 5) => 0)
      (check (run "ln -s absent src/broken" :cwd root :timeout 5) => 0)
      (check
        (cdr (assoc 'directory? (car (path-completion-items root root "src/link"))))
        =>
        #t
      ) ;check
      (check (names "src/brok") => '("src/broken"))
      (unless (equal? (getlogin) "root")
        (dynamic-wind (lambda () (check (run "chmod 000 src/ui" :cwd root :timeout 5) => 0))
          (lambda () (check (names "src/ui/") => '()))
          (lambda () (check (run "chmod 700 src/ui" :cwd root :timeout 5) => 0))
        ) ;dynamic-wind
      ) ;unless
    ) ;unless
  ) ;lambda
) ;with-temp-dir

(check-report)
