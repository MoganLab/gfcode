;; at-file-search
;; 从 at-file 上下文的 query 生成候选，不负责菜单或写回。
;; 语法
;; ----
;; (at-file-search cwd query :tool path :spawn spawn :cancelled? pred :timeout-ms ms)
;; 参数
;; ----
;; cwd 和 query 是字符串。spawn 接收 argv、目录和输出文件，返回进程控制过程。
;; 返回值
;; ----
;; (items 候选 ...) 或 (unavailable)、(cancelled)、(timeout)、(error)。
(import (scheme base)
  (liii check)
  (liii path)
  (liii os)
  (liii list)
  (liii string)
  (liii tempfile)
  (gfcode app interactive at-file-search)
) ;import
(check-set-mode! 'report-failed)
(with-temp-dir
  (lambda (cwd)
    (define calls '())
    (define events '())
    (define stop? #f)
    (define hang? #f)
    (define code 0)
    (define direct '("./top/" "solo" "same" "bad\nname"))
    (define recursive '("./top/" "deep/same" "top/data"))
    (define (spawn argv dir out)
      (set! calls (cons (cons dir argv) calls))
      (let ((paths (if (member "--max-depth" argv) direct recursive)))
        (path-write-bytes out
          (string->utf8
            (apply string-append (map (lambda (p) (string-append p (string #\nul))) paths))
          ) ;string->utf8
        ) ;path-write-bytes
      ) ;let
      (lambda (op)
        (set! events (cons op events))
        (case op
         ((wait) (if hang? (begin (set! stop? #t) #f) code))
        ) ;case
      ) ;lambda
    ) ;define
    (define (search q . opts)
      (set! calls '())
      (set! events '())
      (set! stop? #f)
      (apply at-file-search cwd q :tool "fd" :spawn spawn :home cwd opts)
    ) ;define
    (define (values-of q)
      (map (lambda (x) (cdr (assoc 'value x))) (cdr (search q)))
    ) ;define
    (mkdir (path->string (path-join cwd "sub")))
    (check (values-of "") => '("top" "same" "solo" "top/data" "deep/same"))
    (check (length calls) => 2)
    (check (member "--max-depth" (car calls)) => #f)
    (check (cadr (member "--max-depth" (cadr calls))) => "1")
    (for-each
      (lambda (args)
        (check (car args) => cwd)
        (check (cadr (member "--max-results" args)) => "100")
        (check (member "--" args) => '("--" ""))
      ) ;lambda
      calls
    ) ;for-each
    (check (values-of "sam") => '("same" "deep/same"))
    (check (values-of "~/sub/sam") => '("~/sub/same" "~/sub/deep/same"))
    (check (path->string (path-resolve (caar calls)))
      =>
      (path->string (path-resolve (path-join cwd "sub")))
    ) ;check
    (check (values-of "sub/../sam") => '("sub/../same" "sub/../deep/same"))
    (check (values-of "op/da") => '("top/data"))
    (check
      (not (not (member "--full-path" (car calls))))
      =>
      #t
    ) ;check
    (for-each
      (lambda (q)
        (set! direct (list q))
        (check (values-of q) => (list q))
        (check (member "--" (car calls)) => (list "--" q))
      ) ;lambda
      '("-x" "a.b[" "a b")
    ) ;for-each
    (set! direct '("ada" "aa" "ada/" "adata" "xxada"))
    (set! recursive '("deep/ada/" "deep/ada" "ada-place/x" "a/ada-x/"))
    (check (values-of "ada")
      =>
      '("deep/ada" "ada" "a/ada-x" "adata" "xxada" "ada-place/x")
    ) ;check
    (set! direct '("z"))
    (set! recursive
      (map (lambda (n) (string-append "deep/" (number->string n))) (iota 110))
    ) ;set!
    (let ((vs (values-of "")))
      (check (length vs) => 20)
      (check (car vs) => "z")
    ) ;let
    (check (search "no-match") => '(items))
    (check (search "" :cancelled? (lambda () (member 'close events)))
      =>
      '(cancelled)
    ) ;check
    (check (length calls) => 1)
    (set! hang? #t)
    (check (search "" :cancelled? (lambda () stop?)) => '(cancelled))
    (check (length calls) => 1)
    (check (reverse events) => '(wait kill reap close))
    (check (search "" :timeout-ms 100) => '(timeout))
    (check (length calls) => 1)
    (check (car events) => 'close)
    (set! hang? #f)
    (set! code 1)
    (check (search "") => '(error))
    (check (at-file-search cwd "" :tool #f) => '(unavailable))
  ) ;lambda
) ;with-temp-dir

(check-report)
