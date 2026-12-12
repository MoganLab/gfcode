;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; 项目结构探测：gfproject.json 定位与 domain 声明解析。
;; 供 discovery 判定项目根、区分 domain 内部库子树与扩展目录。

(define-library (liii pi code core extensions discovery project)
  (import (scheme base)
    (scheme process-context)
    (liii json)
    (liii list)
    (liii path)
    (liii string)
  ) ;import
  (export %find-project-root %project-domain-roots %domain-lib-root?
    %resolve-builtin-dirs %dedup-paths
  ) ;export
  (begin

    ;; 定位项目根：从 dir 逐级向上查找含 gfproject.json 的目录。
    ;; gf test 以 domain 根为 cwd（如 <repo>/code），项目根在其父目录，
    ;; 故不能只看 cwd 自身。
    (define (%find-project-root dir)
      (let loop
        ((d (path-absolute (path dir))))
        (cond ((path-exists? (path-join d "gfproject.json")) d)
              ((path=? d (path-parent d)) #f)
              (else (loop (path-parent d)))
        ) ;cond
      ) ;let
    ) ;define

    ;; 读取 gfproject.json 的 domains 声明，返回 ((name . root-dir) ...)。
    ;; 文件缺失、解析失败或无 domains 时返回 '()。
    (define (%read-domain-roots marker)
      ;; 先词法绝对化：path-join 会折叠 "." 段（如 (path-join "." "x") => "x"），
      ;; 相对 marker 在 domain 根 cwd 下会误指 cwd 自身而非父目录。
      (let ((marker (path-absolute marker)))
        (if (not (path-exists? marker))
          '()
          (catch #t
            (lambda () (%parse-domain-roots (string->json (path-read-text marker))))
            (lambda args '())
          ) ;catch
        ) ;if
      ) ;let
    ) ;define

    (define (%parse-domain-roots data)
      (let ((domains (and (json-object? data)
                       (json-contains-key? data "domains")
                       (json-ref data "domains")
                     ) ;and
            ) ;domains
           ) ;
        (if (json-object? domains)
          (map (lambda (name) (%domain-root-entry domains name)) (json-keys domains))
          '()
        ) ;if
      ) ;let
    ) ;define

    (define (%domain-root-entry domains name)
      (let ((entry (json-ref domains name)))
        (cons name
          (if (and (json-object? entry) (json-contains-key? entry "root"))
            (json-ref entry "root")
            name
          ) ;if
        ) ;cons
      ) ;let
    ) ;define

    ;; load-path 根对应项目的 domains 声明：gfproject.json 可能在根本目录
    ;; （root 即项目根）或其父目录（root 是 domain 根，如 <repo>/app）。
    (define (%project-domain-roots root)
      (let ((own (%read-domain-roots (path-join root "gfproject.json"))))
        (if (pair? own)
          own
          (%read-domain-roots (path-join (path-parent root) "gfproject.json"))
        ) ;if
      ) ;let
    ) ;define

    ;; domain 内部库子树判定：gfcode/<域名>/ 存在且不是带 index.scm 的
    ;; 扩展包时，该 gfcode/ 是 domain 内部库子树（如 app/gfcode/app/）
    ;; 而非扩展目录。带 index.scm 的包（web-search/gfcode/web-search/、
    ;; guard/gfcode/guard/）是扩展包，即使与 domain 同名也仍须扫描。
    ;; normalize 为词法路径归一化函数，由调用方提供。
    (define (%domain-lib-root? root domain-roots normalize)
      (let ((root-name (path-name root)))
        (and (string? root-name)
          (not (string-null? root-name))
          (or (%domain-self-subdir? root root-name)
            (%parent-domain-match? root domain-roots normalize)
          ) ;or
        ) ;and
      ) ;let
    ) ;define

    (define (%domain-self-subdir? root root-name)
      (let ((self-dir (path-join root "gfcode" root-name)))
        (and (path-exists? self-dir)
          (path-dir? self-dir)
          (not (path-exists? (path-join self-dir "index.scm")))
        ) ;and
      ) ;let
    ) ;define

    ;; 父目录层的 domain 声明匹配：root 本身是声明的 domain 根
    ;; （如 <repo>/app）且 gfcode/<域名>/ 是库子树时同样跳过。
    ;; 先绝对化 root 再取 parent：相对路径的 path-parent 会停在 "."，
    ;; 导致 "../app" 的父目录误判为仓库根自身。
    (define (%parent-domain-match? root domain-roots normalize)
      (let ((parent (path-parent (path-absolute root))))
        (find (lambda (d)
                (and (%domain-dir=? root parent d normalize)
                  (%domain-self-subdir? root (car d))
                ) ;and
              ) ;lambda
          domain-roots
        ) ;find
      ) ;let
    ) ;define

    ;; 词法归一化后比较（折叠 .. 段）：load-path 常含 "../app" 这类
    ;; 相对路径，path-absolute 不折叠 ..，直接 path=? 会漏判。
    (define (%domain-dir=? root parent d normalize)
      (string=? (normalize root) (normalize (path-join parent (path (cdr d)))))
    ) ;define

    ;; 内置层扫描目录：PI_BUILTIN_EXTENSIONS_DIR 显式指定时只用该目录，
    ;; 保证隔离；相对路径按项目根解析（gf test 以 domain 根为 cwd，
    ;; 不能按进程 cwd 解析）。未指定时 = 默认内置目录 + 源码树各 domain
    ;; 的 gfcode/ 目录 + 项目级 .gf/gfcode。
    (define (%resolve-builtin-dirs builtin-dir source-candidates project-root)
      (cond
       ((get-environment-variable "PI_BUILTIN_EXTENSIONS_DIR")
        =>
        (lambda (dir) (list (%resolve-env-dir dir project-root)))
       ) ;
       (else
         (append (list builtin-dir)
           source-candidates
           (if project-root
             (list (path-join project-root ".gf" "gfcode"))
             (list (path ".gf/gfcode") (path "../.gf/gfcode"))
           ) ;if
         ) ;append
       ) ;else
      ) ;cond
    ) ;define

    (define (%resolve-env-dir dir project-root)
      (if (and project-root (path-relative? (path dir)))
        (path-join project-root dir)
        dir
      ) ;if
    ) ;define

    ;; 按归一化路径去重，保持原有顺序。
    (define (%dedup-paths dirs normalize)
      (let loop
        ((rest dirs) (seen '()) (out '()))
        (if (null? rest)
          (reverse out)
          (let ((key (normalize (car rest))))
            (loop (cdr rest)
              (cons key seen)
              (if (member key seen) out (cons (car rest) out))
            ) ;loop
          ) ;let
        ) ;if
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
