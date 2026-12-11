;; completion-context
;; 识别光标前的补全请求。
;;
;; 语法
;; ----
;; (completion-context lines row col reason)
;;
;; 参数
;; ----
;; lines : list? 逻辑行。
;; row : integer? 行号。
;; col : integer? 码点列。
;; reason : symbol? natural、tab 或 refresh。
;;
;; 返回值
;; ----
;; list? 或 #f；依次为类型、原前缀、查询、引号标志和起点。

(import (scheme base)
  (liii check)
  (liii unicode)
  (gfcode app interactive completion-context)
) ;import
(check-set-mode! 'report-failed)
(for-each
  (lambda (c)
    (let* ((line (car c))
           (row (cadr c))
           (lines (if (= row 0) (list line) (list "/mo" line)))
          ) ;
      (check (completion-context lines row (utf8-string-length line) (caddr c))
        =>
        (list-ref c 3)
      ) ;check
    ) ;let*
  ) ;lambda
  '(("/mo" 0 natural (command "/mo" "mo" #f 0))
    ("  /zzz" 0 tab (command "/zzz" "zzz" #f 2))
    ("/tmp/fi" 0 tab (command "/tmp/fi" "tmp/fi" #f 0))
    ("/tmp/fi" 1 tab #f)
    ("请看 /tmp/fi" 1 tab (path "/tmp/fi" "/tmp/fi" #f 3))
    ("/model " 0 tab #f)
    ("/model src" 0 tab (path "src" "src" #f 7))
    ("/model " 0 natural (argument "" "" #f 7))
    ("/cmd @edi" 0 natural (at-file "@edi" "edi" #f 5))
    ("请看：@设计" 0 natural (at-file "@设计" "设计" #f 3))
    ("foo@example.com" 0 natural #f)
    ("请看@设计" 0 natural #f)
    ("key=@foo" 0 natural #f)
    ("key=src" 0 tab (path "src" "src" #f 4))
    ("看 (@\"有 空" 0 natural (at-file "@\"有 空" "有 空" #t 3))
    ("word(@foo" 0 natural #f)
    ("app/[slug]/" 0 refresh (path "app/[slug]/" "app/[slug]/" #f 0))
    ("! @foo" 0 natural #f)
    ("src" 0 natural #f)
    ("" 0 tab (path "" "" #f 0))
    ("/" 0 tab (command "/" "" #f 0))
    ("/中文 参数" 0 refresh (argument "参数" "参数" #f 4))
    (" " 0 tab (path "" "" #f 1)))
) ;for-each

(check-report)
