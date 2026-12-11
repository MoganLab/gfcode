;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi code core extensions discovery)
  (import (scheme base)
    (scheme process-context)
    (liii string)
    (liii list)
    (liii path)
    (liii os)
    (liii sort)
    (liii pi code core tools read)
  ) ;import
  (export pi-scan-extension-dir pi-discover-extensions
    pi-default-builtin-extensions-dir pi-disable-guard! pi-guard-disabled?
  ) ;export
  (begin

    ;; --no-guard 开关：置位后 discovery 直接过滤掉内置 guard 扩展，
    ;; guard 不注册 tool_call 监听器，也就没有任何 guard 规则生效。
    ;;
    ;; 只用进程内 flag + argv，绝不写环境变量：putenv 会被子进程继承，
    ;; agent 启动的 gf pi 会跟着变成 no-guard。
    ;; TUI 的 agent 跑在 go 起的独立 s7 会话，主会话的进程内 flag 对 worker
    ;; 不可见；但 worker 与主会话同进程、共享 argv，故再从 (command-line)
    ;; 兜底识别 --no-guard，保证 worker 会话同样生效。
    (define *guard-disabled* #f)

    (define (%guard-cli-arg?)
      (let ((argv (command-line)))
        (and (list? argv) (and (member "--no-guard" argv) #t))
      ) ;let
    ) ;define

    (define (pi-disable-guard!)
      (set! *guard-disabled* #t)
    ) ;define

    (define (pi-guard-disabled?)
      (or *guard-disabled* (%guard-cli-arg?))
    ) ;define

    ;; 源码树内的扩展候选目录：除 .gf/gfcode 外，各 domain 根下的
    ;; gfcode/ 目录（如 review/gfcode、web-search/gfcode）
    ;; 也参与内置发现；同一 gfcode 目录只收录一次。
    ;;
    ;; 注意：当 load-path 含项目仓库的父目录（如 "." 解析到 ~/git）时，
    ;; 会发现名为 gfcode 的项目仓库根目录（~/git/gfcode，含 gfproject.json）。
    ;; 该目录是包源码树，其下 .scm 声明为 (liii pi ...) 等非扩展库，
    ;; 一旦被当作扩展目录扫描，load-path 推导出的预期库名 (gfcode agent ...)
    ;; 与文件实际声明不符，触发大量 "failed to load extension" 警告。
    ;; 故收录前排除自身含 gfproject.json 的 gfcode/ 目录（项目根标记）。
    (define (%extension-dir? dir)
      (and (path-dir? dir) (not (path-exists? (path-join dir "gfproject.json"))))
    ) ;define

    (define (%source-tree-extension-candidates)
      (let loop
        ((roots *load-path*) (acc '()))
        (if (null? roots)
          (reverse acc)
          (let* ((root (path (car roots)))
                 (gfcode-dir (path-join root "gfcode"))
                 ;; 跳过 domain 库根：<root>/gfcode/<root-name>/ 存在时，该
                 ;; gfcode 目录是 domain 内部库子树（如 app/gfcode/app/...）
                 ;; 而非扩展目录；扩展目录下直接放 extension 包或 .scm。
                 (domain-lib-root?
                   (let ((root-name (path-name root)))
                     (and (string? root-name)
                       (not (string-null? root-name))
                       (path-exists? (path-join gfcode-dir root-name))
                       (path-dir? (path-join gfcode-dir root-name))
                     ) ;and
                   ) ;let
                 ) ;domain-lib-root?
                 (next-acc (if (and (%extension-dir? gfcode-dir) (not domain-lib-root?))
                             (cons gfcode-dir acc)
                             acc
                           ) ;if
                 ) ;next-acc
                ) ;
            (loop (cdr roots)
              (let dedup
                ((rest next-acc) (seen '()) (out '()))
                (if (null? rest)
                  (reverse out)
                  (let ((key (%normalize-path (car rest))))
                    (dedup (cdr rest)
                      (cons key seen)
                      (if (member key seen) out (cons (car rest) out))
                    ) ;dedup
                  ) ;let
                ) ;if
              ) ;let
            ) ;loop
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    (define (pi-default-builtin-extensions-dir)
      (let ((env-dir (get-environment-variable "PI_BUILTIN_EXTENSIONS_DIR")))
        (if
          (and (string? env-dir) (not (string-null? (string-trim-both env-dir))))
          env-dir
          (let* ((candidates (append (%source-tree-extension-candidates)
                               (list (path ".gf/gfcode") (path "../.gf/gfcode"))
                             ) ;append
                 ) ;candidates
                 (found
                   (find (lambda (c) (and (path-exists? c) (path-dir? c))) candidates)
                 ) ;found
                ) ;
            (if found (path->string (path-resolve found)) ".gf/gfcode")
          ) ;let*
        ) ;if
      ) ;let
    ) ;define

    ;; 纯词法绝对路径规范化：解析为绝对路径并折叠 . 和 .. 段，
    ;; 统一为 Posix 斜杠风格。不调用 path-resolve（realpath），
    ;; 以便保留软链接结构（如 ~/.gf/gfcode/<name> 指向外部开发源码），
    ;; 保证其相对前缀与扩展库名推导正常工作。
    (define (%normalize-path p)
      (let* ((abs-p (path-absolute (path p))) (parts (vector->list (path-parts abs-p))))
        (let loop
          ((rest parts) (acc '()))
          (cond
           ((null? rest) (path-as-posix (path-from-parts (list->vector (reverse acc)))))
           ((or (string=? (car rest) ".") (string-null? (car rest))) (loop (cdr rest) acc))
           ((string=? (car rest) "..")
            (if (or (null? acc) (<= (length acc) 1))
              (loop (cdr rest) acc)
              (loop (cdr rest) (cdr acc))
            ) ;if
           ) ;
           (else (loop (cdr rest) (cons (car rest) acc)))
          ) ;cond
        ) ;let
      ) ;let*
    ) ;define

    (define (%path-relative-to root target)
      (let* ((root-str (%normalize-path root))
             (target-str (%normalize-path target))
             (prefix (string-append root-str "/"))
            ) ;
        (if (string-starts? target-str prefix)
          (substring target-str (string-length prefix) (string-length target-str))
          #f
        ) ;if
      ) ;let*
    ) ;define

    (define (%library-name root path-str)
      (let ((relative (%path-relative-to root path-str)))
        (if (and relative (string-ends? relative ".scm"))
          (map string->symbol
            (string-split (substring relative 0 (- (string-length relative) 4)) "/")
          ) ;map
          #f
        ) ;if
      ) ;let
    ) ;define

    (define (%library-entry root path-str)
      (let ((name (%library-name root path-str)))
        (and name
          (list (cons 'type 'library)
            (cons 'name name)
            (cons 'root (%normalize-path root))
            (cons 'path (%normalize-path path-str))
          ) ;list
        ) ;and
      ) ;let
    ) ;define

    ;; 多文件扩展包：gfcode/<dir>/ 下存在 index.scm 时，只有 index.scm
    ;; 是扩展入口（导出 extension 工厂），同目录其余 .scm 为内部子库，
    ;; 不作为独立扩展加载。
    (define (%package-index-path? root path-str)
      (let* ((p (path path-str)) (dir (path-parent p)))
        (and (string=? (path-name p) "index.scm")
          (not (string=? (%normalize-path dir) (%normalize-path root)))
        ) ;and
      ) ;let*
    ) ;define

    (define (%valid-library-file? name)
      (and (not (string-null? name))
        (not (char=? (string-ref name 0) #\.))
        (string-ends? name ".scm")
      ) ;and
    ) ;define

    (define (%scan-library-tree root relative)
      (let ((dir (if (string-null? relative) (path root) (path-join (path root) relative)))
           ) ;
        (if (not (and (path-exists? dir) (path-dir? dir)))
          '()
          (let ((names
                  (catch #t
                    (lambda () (vector->list (listdir (path->string dir))))
                    (lambda args '())
                  ) ;catch
                ) ;names
               ) ;
            (append-map
              (lambda (name)
                (let* ((child-relative (if (string-null? relative) name (string-append relative "/" name))
                       ) ;child-relative
                       (child (path-join dir name))
                      ) ;
                  (cond
                   ((path-file? child)
                    (if (%valid-library-file? name) (list (%normalize-path child)) '())
                   ) ;
                   ((and (path-dir? child)
                      (not (string-null? name))
                      (not (char=? (string-ref name 0) #\.))
                    ) ;and
                    (%scan-library-tree root child-relative)
                   ) ;
                   (else '())
                  ) ;cond
                ) ;let*
              ) ;lambda
              (list-sort string<? names)
            ) ;append-map
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define (%filter-package-files root files package-dirs)
      (filter
        (lambda (p)
          (or (%package-index-path? root p)
            (not
              (member (%normalize-path (path-parent (path p))) package-dirs)
            ) ;not
          ) ;or
        ) ;lambda
        files
      ) ;filter
    ) ;define

    (define (pi-scan-extension-dir dir)
      (let ((root (%normalize-path dir)))
        (if (and (path-exists? (path root)) (path-dir? (path root)))
          (let* ((files (%scan-library-tree root ""))
                 (package-dirs
                   (map
                     (lambda (p) (%normalize-path (path-parent (path p))))
                     (filter (lambda (p) (%package-index-path? root p)) files)
                   ) ;map
                 ) ;package-dirs
                 (effective (%filter-package-files root files package-dirs))
                ) ;
            (filter pair?
              (map
                (lambda (p) (%library-entry (path-parent (path root)) p))
                effective
              ) ;map
            ) ;filter
          ) ;let*
          '()
        ) ;if
      ) ;let
    ) ;define

    (define (%extension-key entry)
      (let ((name
              (cond
               ((pair? entry) (cond ((assq 'name entry) => cdr) (else #f)))
               (else #f)
              ) ;cond
            ) ;name
           ) ;
        (if (and (pair? name) (eq? (car name) 'gfcode))
          (string-join (map symbol->string (cdr name)) "/")
          (string-join (map symbol->string name) "/")
        ) ;if
      ) ;let
    ) ;define

    ;; guard 扩展入口固定为 (gfcode guard index)，key 为 "guard/index"。
    (define (%guard-extension? entry)
      (let ((name
              (cond
               ((pair? entry) (cond ((assq 'name entry) => cdr) (else #f)))
               (else #f)
              ) ;cond
            ) ;name
           ) ;
        (equal? name '(gfcode guard index))
      ) ;let
    ) ;define

    (define (%protected-extension? key protected-names)
      (let loop
        ((rest protected-names))
        (cond ((null? rest) #f)
              ((string=? key (car rest)) #t)
              (else (loop (cdr rest)))
        ) ;cond
      ) ;let
    ) ;define

    (define (%find-existing-entry key result)
      (let loop
        ((rest result))
        (cond ((null? rest) #f)
              ((string=? key (%extension-key (car rest))) (car rest))
              (else (loop (cdr rest)))
        ) ;cond
      ) ;let
    ) ;define

    (define (%merge-extension-layer entries new-entries protected-names)
      (let ((result entries) (valid (filter pair? new-entries)))
        (for-each
          (lambda (entry)
            (let ((key (%extension-key entry)))
              (when (and key (not (%protected-extension? key protected-names)))
                (let ((existing (%find-existing-entry key result)))
                  (if existing
                    (begin
                      (set-car! existing (car entry))
                      (set-cdr! existing (cdr entry))
                    ) ;begin
                    (set! result (append result (list entry)))
                  ) ;if
                ) ;let
              ) ;when
            ) ;let
          ) ;lambda
          valid
        ) ;for-each
        result
      ) ;let
    ) ;define

    (define (%config-library-root)
      (let ((config-dir (path (gf-get-config-dir))))
        (if (string=? (path-name config-dir) "agent")
          (path-parent config-dir)
          config-dir
        ) ;if
      ) ;let
    ) ;define

    (define (pi-discover-extensions . options)
      (let* ((builtin-option (if (memq ':builtin-dir options)
                               (pi-keyword-value :builtin-dir options #f)
                               (pi-default-builtin-extensions-dir)
                             ) ;if
             ) ;builtin-option
             (builtin-dir
               (if (string=? (path-name (path builtin-option)) "gfcode")
                 builtin-option
                 (path-join (path builtin-option) "gfcode")
               ) ;if
             ) ;builtin-dir
             (cwd-dir (pi-keyword-value :cwd options (getcwd)))
             (include-builtin? (pi-keyword-value ':include-builtin? options #t))
             (user-entries (pi-scan-extension-dir (path-join (%config-library-root) "gfcode"))
             ) ;user-entries
             (project-entries (pi-scan-extension-dir (path-join (path cwd-dir) ".gf" "gfcode"))
             ) ;project-entries
             ;; 内置层 = 默认内置目录 + 源码树各 domain 的 gfcode/ 目录；
             ;; 按归一化路径去重，同名扩展由 %merge-extension-layer 仲裁。
             ;; PI_BUILTIN_EXTENSIONS_DIR 显式指定时只用该目录，保证隔离。
             (builtin-dirs
               (let dedup
                 ((rest
                    (cond ((not include-builtin?) '())
                          ((get-environment-variable "PI_BUILTIN_EXTENSIONS_DIR")
                           =>
                           (lambda (dir) (list dir))
                          ) ;
                          (else (append (list builtin-dir)
                                  (%source-tree-extension-candidates)
                                  (list (path ".gf/gfcode") (path "../.gf/gfcode"))
                                ) ;append
                          ) ;else
                    ) ;cond
                  ) ;rest
                  (seen '())
                  (out '())
                 ) ;
                 (if (null? rest)
                   (reverse out)
                   (let ((key (%normalize-path (car rest))))
                     (dedup (cdr rest)
                       (cons key seen)
                       (if (member key seen) out (cons (car rest) out))
                     ) ;dedup
                   ) ;let
                 ) ;if
               ) ;let
             ) ;builtin-dirs
             (builtin-entries (append-map pi-scan-extension-dir builtin-dirs))
             (project-gfcode-dir (path-join (path cwd-dir) ".gf" "gfcode"))
             ;; 内置扩展与项目扩展统一位于 .gf/gfcode：cwd 的 .gf/gfcode 即内置目录
             ;; 时只扫描一次，避免同名副本重复注册；用户级 ~/.gf/gfcode 作为中间层。
             (builtin-is-project? (string=? (%normalize-path builtin-dir) (%normalize-path project-gfcode-dir))
             ) ;builtin-is-project?
             (protected-names '())
             (builtin-layer (%merge-extension-layer '() builtin-entries '()))
             (user-layer (%merge-extension-layer builtin-layer user-entries protected-names))
             (project-layer (%merge-extension-layer user-layer
                              (if builtin-is-project? '() project-entries)
                              protected-names
                            ) ;%merge-extension-layer
             ) ;project-layer
            ) ;
        (if (pi-guard-disabled?)
          (filter (lambda (entry) (not (%guard-extension? entry))) project-layer)
          project-layer
        ) ;if
      ) ;let*
    ) ;define

  ) ;begin
) ;define-library
