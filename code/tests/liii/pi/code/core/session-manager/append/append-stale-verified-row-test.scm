;; append-session-entry-at-leaf! 在 verified-leaf? #t 且 verified-row 过期时不得注入空行
;; verified-row 指向的行不是文件最后一行或已越界时，旧实现把「行不存在」与
;; 「行未以换行结尾」都折叠成 #f，调用方一律补一个换行，于是在 JSONL 中拼出
;; 空行并使运行时缓存的行号错位。修复后仅当该行存在且是文件最后一行时才按
;; 该行判断是否补换行，其余情况回退到按文件实际末行判断。
;;
;; 语法
;; ----
;; (append-session-entry-at-leaf! file leaf make-entry verified-leaf? row-receiver verified-row)
;; 在会话头 + 两条条目的会话上，以 verified-leaf? #t 传入过期的 verified-row
;; （非末行、越界）追加条目，断言文件无空行且每行可解析。
;;
;; 参数
;; ----
;; file : 会话文件路径。leaf : 父条目 id。make-entry : 条目构造过程。
;; verified-leaf? : #t 表示调用方已校验父条目。row-receiver : 行号回调或 #f。
;; verified-row : 调用方缓存的已校验叶所在行号（0 起）。
;;
;; 返回值
;; ----
;; 追加成功返回新 id；任何 verified-row 取值下文件都不含空行，每行均可解析为
;; 含 id 的 JSON 对象；末行缺换行时按实际末行补换行，不产生空行。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii path)
  (liii uuid)
  (liii json)
  (liii pi code core session-entry)
  (liii pi code core session-manager)
) ;import
(check-set-mode! 'report-failed)

(define (state id parent ts)
  (pi-session-custom-entry id parent ts "plan" "private")
) ;define

(define (make-session name)
  (let ((file (path->string (path-join (path-temp-dir) (string-append name (uuid4))))))
    (save-session-header! file "header" "ts" "/project")
    (let* ((root (append-session-entry-at-leaf! file #f state))
           (a (append-session-entry-at-leaf! file root state))
          ) ;
      (list file root a)
    ) ;let*
  ) ;let
) ;define

(define (lines-valid? lines)
  (every
    (lambda (line)
      (let ((obj (catch #t (lambda () (string->json line)) (lambda _ #f))))
        (and (string? line)
          (> (string-length line) 0)
          (json-object? obj)
          (assoc "id" obj)
        ) ;and
      ) ;let
    ) ;lambda
    lines
  ) ;every
) ;define

;; 去掉文件结尾换行，模拟被外部写入者截断的 JSONL 尾部。
(define (strip-final-newline! p-str)
  (let ((lines (path-read-lines p-str)) (port (open-output-file p-str)))
    (let loop
      ((rest lines))
      (cond ((null? rest) #t)
            ((null? (cdr rest)) (display (car rest) port))
            (else
              (display (car rest) port)
              (newline port)
              (loop (cdr rest))
            ) ;else
      ) ;cond
    ) ;let
    (close-output-port port)
  ) ;let
) ;define

;; 1. verified-row 指向存在的非末行：不得补换行拼出空行。
(let* ((sess (make-session "stale-row-")) (file (car sess)) (a (caddr sess)))
  (dynamic-wind (lambda () #t)
    (lambda ()
      (let ((id (append-session-entry-at-leaf! file a state #t #f 0)))
        (check (string? id) => #t)
        (let ((lines (path-read-lines file)))
          (check (length lines) => 4)
          (check (lines-valid? lines) => #t)
        ) ;let
      ) ;let
    ) ;lambda
    (lambda () (when (path-exists? file) (path-unlink file)))
  ) ;dynamic-wind
) ;let*

;; 2. verified-row 越界：不得补换行拼出空行。
(let* ((sess (make-session "stale-row-oob-")) (file (car sess)) (a (caddr sess)))
  (dynamic-wind (lambda () #t)
    (lambda ()
      (let ((id (append-session-entry-at-leaf! file a state #t #f 99)))
        (check (string? id) => #t)
        (let ((lines (path-read-lines file)))
          (check (length lines) => 4)
          (check (lines-valid? lines) => #t)
        ) ;let
      ) ;let
    ) ;lambda
    (lambda () (when (path-exists? file) (path-unlink file)))
  ) ;dynamic-wind
) ;let*

;; 3. verified-row 是末行且该行已以换行结尾：不补换行。
(let* ((sess (make-session "stale-row-last-")) (file (car sess)) (a (caddr sess)))
  (dynamic-wind (lambda () #t)
    (lambda ()
      (let ((id (append-session-entry-at-leaf! file a state #t #f 2)))
        (check (string? id) => #t)
        (let ((lines (path-read-lines file)))
          (check (length lines) => 4)
          (check (lines-valid? lines) => #t)
        ) ;let
      ) ;let
    ) ;lambda
    (lambda () (when (path-exists? file) (path-unlink file)))
  ) ;dynamic-wind
) ;let*

;; 4. verified-row 是末行且该行缺换行：补换行，保持记录边界。
(let* ((sess (make-session "stale-row-unterminated-")) (file (car sess)) (a (caddr sess)))
  (dynamic-wind (lambda () #t)
    (lambda ()
      (strip-final-newline! file)
      (let ((id (append-session-entry-at-leaf! file a state #t #f 2)))
        (check (string? id) => #t)
        (let ((lines (path-read-lines file)))
          (check (length lines) => 4)
          (check (lines-valid? lines) => #t)
        ) ;let
      ) ;let
    ) ;lambda
    (lambda () (when (path-exists? file) (path-unlink file)))
  ) ;dynamic-wind
) ;let*

;; 5. verified-row 过期且文件末行缺换行：按实际末行补换行，不产生空行。
(let* ((sess (make-session "stale-row-fallback-")) (file (car sess)) (a (caddr sess)))
  (dynamic-wind (lambda () #t)
    (lambda ()
      (strip-final-newline! file)
      (let ((id (append-session-entry-at-leaf! file a state #t #f 0)))
        (check (string? id) => #t)
        (let ((lines (path-read-lines file)))
          (check (length lines) => 4)
          (check (lines-valid? lines) => #t)
        ) ;let
      ) ;let
    ) ;lambda
    (lambda () (when (path-exists? file) (path-unlink file)))
  ) ;dynamic-wind
) ;let*

(check-report)
