;; at-file-search
;; 验证真实 fd 的忽略规则、路径显示与查询。
;; 语法
;; ----
;; (at-file-search cwd query)
;; 参数
;; ----
;; cwd 是临时 Git 仓库根目录；query 不含开头的 @。
;; 返回值
;; ----
;; (items 候选 ...)；没有 fd/fdfind 时为 (unavailable)。
(import (scheme base)
  (scheme write)
  (liii check)
  (liii os)
  (liii path)
  (liii tempfile)
  (only (liii subprocess) run)
  (gfcode app interactive at-file-search)
) ;import
(check-set-mode! 'report-failed)
(with-temp-dir
  (lambda (root)
    (define (local s)
      (path->string (path-join root s))
    ) ;define
    (define (search q)
      (at-file-search root q)
    ) ;define
    (define (names q)
      (map (lambda (i) (cdr (assoc 'value i))) (cdr (search q)))
    ) ;define
    (if (equal? (search "") '(unavailable))
      (display "SKIP: fd/fdfind unavailable\n")
      (begin
        (check (run "git init -q" :cwd root) => 0)
        (mkdir (local "src"))
        (path-write-text (local ".gitignore") "ignored\n")
        (for-each (lambda (s) (path-write-text (local s) ""))
          '("src/中文" ".hidden" "ignored" "-x.[")
        ) ;for-each
        (check (names "") => '("src" "-x.[" ".hidden" ".gitignore" "src/中文"))
        (check (search ".git/") => '(items))
        (check (names "-x.[") => '("-x.["))
        (check (names "rc/中") => '("src/中文"))
        (check (names "src/中") => '("src/中文"))
        (unless (os-windows?)
          (check (run "ln -s src link" :cwd root) => 0)
          (check
            (cdr (assoc 'directory? (cadr (search "link"))))
            =>
            #t
          ) ;check
          (check (names "中") => '("src/中文" "link/中文"))
        ) ;unless
      ) ;begin
    ) ;if
  ) ;lambda
) ;with-temp-dir

(check-report)
