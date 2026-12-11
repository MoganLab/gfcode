(define-library (gfcode app interactive at-file-search)
  (export at-file-search)
  (import (scheme base)
    (scheme char)
    (scheme time)
    (liii os)
    (liii path)
    (liii shutil)
    (liii string)
    (liii unicode)
    (liii list)
    (liii tempfile)
    (liii subprocess)
  ) ;import
  (begin
    (define (find-tool)
      (if (os-windows?)
        (or (which "fd.exe") (which "fdfind.exe"))
        (or (which "fd") (which "fdfind"))
      ) ;if
    ) ;define

    ;; 子进程直接写私有临时文件，避免等待子进程时 stdout 管道写满，且保留 NUL 字节。
    (define (spawn-fd argv cwd output)
      (let ((proc (process-spawn argv :cwd cwd :stdin 'null :stderr 'discard :stdout output)
            ) ;proc
           ) ;
        (lambda (op)
          (case op
           ((wait) (process-wait proc 20))
           ((kill) (process-kill proc))
           ((reap) (process-wait proc))
           ((close) (process-close proc))
          ) ;case
        ) ;lambda
      ) ;let
    ) ;define

    (define (run-scan spawn argv root output stop)
      (let ((child (spawn argv root output)) (finished? #f))
        (dynamic-wind (lambda () #f)
          (lambda ()
            (let loop
              ()
              (cond ((stop) => list)
                    ((child 'wait)
                     =>
                     (lambda (code)
                       (set! finished? #t)
                       (if (zero? code) (cons 'items (read-paths output)) '(error))
                     ) ;lambda
                    ) ;
                    (else (loop))
              ) ;cond
            ) ;let
          ) ;lambda
          (lambda () (unless finished? (child 'kill) (child 'reap)) (child 'close))
        ) ;dynamic-wind
      ) ;let
    ) ;define

    (define (read-paths file)
      ;; Decode individual NUL records: a non-UTF-8 filename must not discard its neighbours.
      (let* ((data (path-read-bytes file)) (size (bytevector-length data)))
        (let loop
          ((start 0) (i 0) (count 0) (paths '()))
          (cond ((or (= i size) (= count 100)) (reverse paths))
                ((zero? (bytevector-u8-ref data i))
                 (let ((name (guard (err (else #f)) (utf8->string data start i))))
                   (loop (+ i 1) (+ i 1) (+ count 1) (if name (cons name paths) paths))
                 ) ;let
                ) ;
                (else (loop start (+ i 1) count paths))
          ) ;cond
        ) ;let
      ) ;let*
    ) ;define

    (define (scope cwd home query)
      (let* ((cut (+ 1 (or (string-index-right query #\/) -1)))
             (prefix (substring query 0 cut))
             (dir
               (cond ((string-starts? prefix "~/") (path-join home (substring prefix 2)))
                     ((path-absolute? prefix) prefix)
                     (else (path-join cwd prefix))
               ) ;cond
             ) ;dir
            ) ;
        (if (and (> cut 0) (path-dir? dir))
          (list (path->string dir) prefix (substring query cut))
          (list cwd "" query)
        ) ;if
      ) ;let*
    ) ;define

    (define (args tool needle direct?)
      (append (list tool "--type" "f" "--type" "d" "--hidden" "--follow"
                "--exclude" ".git" "--exclude" ".git/**" "--print0"
                "--path-separator" "/" "--ignore-case" "--fixed-strings"
                "--max-results" "100"
              ) ;list
        (if direct? '("--max-depth" "1") '())
        (if (string-contains? needle "/") '("--full-path") '())
        (list "--" needle)
      ) ;append
    ) ;define

    (define (safe-text? text)
      (let* ((bytes (string->utf8 text)) (end (bytevector-length bytes)))
        (let loop
          ((i 0))
          (or (= i end)
            (let ((next (bytevector-advance-utf8-strict bytes i end)))
              (and (> next i)
                (let ((n (utf8->codepoint-at bytes i)))
                  (not (or (< n 32) (<= 127 n 159) (<= 8232 n 8233)))
                ) ;let
                (loop next)
              ) ;and
            ) ;let
          ) ;or
        ) ;let
      ) ;let*
    ) ;define

    (define (match-score query base path dir?)
      (let ((points (cond ((string=? query "") 0)
                          ((string=? query base) 100)
                          ((string-starts? base query) 80)
                          ((string-contains? base query) 50)
                          ((string-contains? path query) 30)
                          (else #f)
                    ) ;cond
            ) ;points
           ) ;
        (and points (+ points (if (and dir? (> points 0)) 10 0)))
      ) ;let
    ) ;define

    ;; 排名键只计算一次；显示前缀只用于展示和写回，不参与命中判定。
    (define (entry raw prefix query)
      (let* ((dir? (string-ends? raw "/"))
             (path (string-remove-suffix (string-remove-prefix raw "./") "/"))
             (base
               (substring path (+ 1 (or (string-index-right path #\/) -1)))
             ) ;base
             (value (string-append prefix path))
             (score (match-score query (string-downcase base) (string-downcase path) dir?))
            ) ;
        (and score
          (not (string=? base ""))
          (safe-text? value)
          (list score
            (string-count path #\/)
            (utf8-string-length path)
            path
            `((value . ,value)
              (directory? . ,dir?)
              (label . ,base)
              (description . ,value))
          ) ;list
        ) ;and
      ) ;let*
    ) ;define

    (define (before? a b)
      (cond
       ((not (= (car a) (car b))) (> (car a) (car b)))
       ((not (= (cadr a) (cadr b))) (< (cadr a) (cadr b)))
       ((not (= (caddr a) (caddr b))) (< (caddr a) (caddr b)))
       (else (string<? (list-ref a 3) (list-ref b 3)))
      ) ;cond
    ) ;define

    (define (rank paths prefix needle)
      (let ((query (string-downcase needle)))
        (let loop
          ((rest paths) (seen '()) (entries '()))
          (if (null? rest)
            (cons 'items
              (map (lambda (e) (list-ref e 4)) (list-take (sort! entries before?) 20))
            ) ;cons
            (let ((e (entry (car rest) prefix query)))
              (if (or (not e) (member (list-ref e 3) seen))
                (loop (cdr rest) seen entries)
                (loop (cdr rest) (cons (list-ref e 3) seen) (cons e entries))
              ) ;if
            ) ;let
          ) ;if
        ) ;let
      ) ;let
    ) ;define

    (define (git-internal? dir)
      (let* ((absolute (path->string (path-resolve dir)))
             (normalized (if (os-windows?) (string-downcase (string-replace absolute "\\" "/")) absolute)
             ) ;normalized
            ) ;
        (member ".git" (string-split normalized #\/))
      ) ;let*
    ) ;define

    (define (two-scans spawn tool stop temp root prefix needle)
      (define (scan direct?)
        (let ((output (path->string (path-join temp (if direct? "direct" "recursive")))))
          (run-scan spawn (args tool needle direct?) root output stop)
        ) ;let
      ) ;define
      (let* ((blocked? (git-internal? root))
             (a (if blocked? '(items) (scan #t)))
             (b
               (cond
                ((or blocked? (not (eq? (car a) 'items))) a)
                ((stop) => list)
                (else (scan #f))
               ) ;cond
             ) ;b
            ) ;
        (cond
         ((not (eq? (car b) 'items)) b)
         ((stop) => list)
         (else (rank (append (cdr a) (cdr b)) prefix needle))
        ) ;cond
      ) ;let*
    ) ;define

    (define* (at-file-search cwd
               query
               (tool (find-tool))
               (spawn spawn-fd)
               (cancelled? (lambda () #f))
               (timeout-ms 5000)
               (home (path-home))
             ) ;at-file-search
      (let ((deadline (+ (current-jiffy) (* (/ timeout-ms 1000) (jiffies-per-second)))))
        (define (stop)
          (cond ((cancelled?) 'cancelled)
                ((>= (current-jiffy) deadline) 'timeout)
                (else #f)
          ) ;cond
        ) ;define
        (guard (err (else '(error)))
          (cond ((stop) => list)
                ((not tool) '(unavailable))
                (else
                  (with-temp-dir (lambda (tmp) (apply two-scans spawn tool stop tmp (scope cwd home query)))
                    "gf-fd-"
                  ) ;with-temp-dir
                ) ;else
          ) ;cond
        ) ;guard
      ) ;let
    ) ;define*
  ) ;begin
) ;define-library
