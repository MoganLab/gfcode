;; pi-review-file-records
;; 读取待审查文件内容并检测其编程语言，生成审查文件记录列表。
;;
;; 语法
;; ----
;; (pi-review-file-records paths)
;;
;; 参数
;; ----
;; paths : list?
;; 待审查的文件路径字符串列表。
;;
;; 返回值
;; ----
;; list?
;; 包含 path、content 与 language 字段的字典列表。文件不存在时内容为空。
;; 文件内容按 Unicode 码点截断，超出上限时追加换行和 [truncated]。

(import (liii check)
  (liii string)
  (liii path)
  (liii tempfile)
  (gfcode code-review files)
) ;import

(check-set-mode! 'report-failed)

(define (fixture name)
  (let loop
    ((candidates (list (string-append "tools/pi/tests/fixtures/code-review/" name)
                   (string-append "tests/fixtures/code-review/" name)
                   (string-append "../../fixtures/code-review/" name)
                 ) ;list
     ) ;candidates
    ) ;
    (cond ((null? candidates) name)
          ((file-exists? (car candidates)) (car candidates))
          (else (loop (cdr candidates)))
    ) ;cond
  ) ;let
) ;define

(define sample-ts (fixture "sample.ts"))

(define sample-py (fixture "sample.py"))

(define missing-ts (fixture "missing.ts"))

;; 读取待审查文件内容并附带语言信息；缺失文件降级为空内容。
(let ((recs (pi-review-file-records (list sample-ts sample-py missing-ts))))
  (check (length recs) => 3)
  (check (cdr (assoc 'path (list-ref recs 0))) => sample-ts)
  (check (cdr (assoc 'language (list-ref recs 0))) => "typescript")
  (check-true
    (string-contains? (cdr (assoc 'content (list-ref recs 0))) "const x")
  ) ;check-true
  (check (cdr (assoc 'path (list-ref recs 1))) => sample-py)
  (check (cdr (assoc 'language (list-ref recs 1))) => "python")
  (check-true
    (string-contains? (cdr (assoc 'content (list-ref recs 1))) "def f")
  ) ;check-true
  (check (cdr (assoc 'language (list-ref recs 2))) => "typescript")
  (check (cdr (assoc 'content (list-ref recs 2))) => "")
) ;let

(check (pi-review-file-records '()) => '())

;; 第 4000 个码点恰好是中文或 emoji，超过上限才追加截断标记。

(define (check-boundary last-char)
  (let ((prefix (string-append (make-string 3999 #\a) last-char)))
    (with-temp-file
      (lambda (file)
        (define (read-content text)
          (path-write-text file text)
          (cdr
            (assq 'content (car (pi-review-file-records (list file))))
          ) ;cdr
        ) ;define
        (check (read-content prefix) => prefix)
        (check (read-content (string-append prefix "尾"))
          =>
          (string-append prefix "\n[truncated]")
        ) ;check
      ) ;lambda
    ) ;with-temp-file
  ) ;let
) ;define

(for-each check-boundary '("中" "🌟"))

(check-report)
