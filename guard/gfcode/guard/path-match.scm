;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; 路径前缀匹配子系统：@tmpdir / @workspace 记号展开、相对 cwd 规范化、
;; 按路径分量逐段比较，以及符号链接物理落点判定。供 (gfcode guard policy)
;; 在 filter 谓词之外完成前缀与写目标的解析。

(define-library (gfcode guard path-match)
  (import (scheme base)
    (scheme char)
    (liii os)
    (liii path)
    (liii path stat)
    (liii string)
    (srfi srfi-13)
    (liii gfsh state)
  ) ;import
  (export expand-tmpdir resolve-against resolve-entry-against parts-prefix?
    physical-path prefix-path normalize-windows-permission-path
  ) ;export
  (begin

    ;; @tmpdir 特殊前缀：规则 pathPrefix 以整段 token "@tmpdir" 开头时，展开为当前
    ;; 平台的临时目录。展开后必须是真实绝对路径，不保留占位符。与 sh-tmp-dir
    ;; 共用同一取值顺序，保证规则侧与写目标侧判定一致。只展开规则侧路径：
    ;; invocation 的写目标保持原样，避免与工具自身的路径解析语义分叉。
    (define %tmpdir-token "@tmpdir")

    (define (tmpdir-root)
      (sh-tmp-dir)
    ) ;define

    (define (path-separator? char)
      (or (char=? char #\/) (char=? char #\\))
    ) ;define

    ;; token 必须独占路径段：@tmpdir、@tmpdir/x 命中，@tmpdirfoo 不命中。
    ;; 返回 token 长度或 #f（不能直接用 and/or，其结果会是布尔值）。
    (define (tmpdir-token-length raw)
      (let ((token-length (string-length %tmpdir-token)))
        (if
          (and (>= (string-length raw) token-length)
            (string-ci=? (substring raw 0 token-length) %tmpdir-token)
            (or (= (string-length raw) token-length)
              (path-separator? (string-ref raw token-length))
            ) ;or
          ) ;and
          token-length
          #f
        ) ;if
      ) ;let
    ) ;define

    (define (expand-tmpdir raw)
      (let ((token-length (tmpdir-token-length raw)))
        (if token-length (string-append (tmpdir-root) (substring raw token-length)) raw)
      ) ;let
    ) ;define

    ;; 路径前缀匹配：两侧都先相对 cwd 规范化为绝对路径，再按路径分量逐段比较，
    ;; 避免 "/ws" 误命中 "/ws-other"。Windows 下比较不区分大小写。
    (define (resolve-against raw base)
      (let ((expanded (path-expanduser (path raw))))
        (if (path-absolute? expanded)
          (path-resolve expanded)
          (path-resolve (path-join (path base) expanded))
        ) ;if
      ) ;let
    ) ;define

    ;; 目录项变更（如 mv 源、touch -h 链接本身）：解析父目录但保留最终项名，
    ;; 不跟随最终符号链接。与 resolve-against 共用相对/绝对/含 ~ 的规范化，
    ;; 但对最终分量只做词法保留，使指向工作区外的链接按目录项词法路径裁决。
    ;; 父目录仍走 path-resolve：父级中的链接物理解析后才能稳定判断前缀归属。
    (define (resolve-entry-against raw base)
      (let ((expanded (path-expanduser (path raw))))
        (let ((abs-path (if (path-absolute? expanded) expanded (path-join (path base) expanded))
              ) ;abs-path
             ) ;
          (let ((name (path-name abs-path)))
            (if (string=? name "..")
              (path-resolve abs-path)
              (path-join (path-resolve (path-parent abs-path)) (path name))
            ) ;if
          ) ;let
        ) ;let
      ) ;let
    ) ;define

    (define (part-equal? left right)
      (if (os-windows?) (string-ci=? left right) (string=? left right))
    ) ;define

    (define (parts-prefix? prefix-parts target-parts)
      (let loop
        ((index 0))
        (cond ((>= index (vector-length prefix-parts)) #t)
              ((>= index (vector-length target-parts)) #f)
              ((part-equal? (vector-ref prefix-parts index) (vector-ref target-parts index))
               (loop (+ index 1))
              ) ;
              (else #f)
        ) ;cond
      ) ;let
    ) ;define

    ;; path-resolve 只把“已存在且可解析”的前缀解析成物理路径：悬空符号链接
    ;; （以及 Windows 下所有符号链接）会原样留在结果里。这时写目标的真实落点
    ;; 不可判定，必须与“确定落在前缀内/外”区分开，否则经链接绕回工作区的写入
    ;; 会被当成工作区外放行。
    (define (stat-of target)
      (catch 'file-not-found-error
        (lambda () (path-stat (path->string target)))
        (lambda _ 'missing)
      ) ;catch
    ) ;define

    ;; 逐级向上检查整条链路：任何一级是符号链接即说明落点尚未解析。
    ;; path-stat 取 lstat 语义，悬空链接同样能识别为符号链接。
    (define (link-free? target)
      (catch #t
        (lambda ()
          (let loop
            ((current target))
            (let ((st (stat-of current)) (parent (path-parent current)))
              (cond ((eq? st 'missing) (if (path-equals? parent current) #t (loop parent)))
                    ((not st) #f)
                    ((path-stat-symlink? st) #f)
                    ((path-equals? parent current) #t)
                    (else (loop parent))
              ) ;cond
            ) ;let
          ) ;let
        ) ;lambda
        (lambda _ #f)
      ) ;catch
    ) ;define

    (define (physical-path raw cwd)
      (let ((resolved (resolve-against raw cwd)))
        (and (link-free? resolved) resolved)
      ) ;let
    ) ;define

    ;; 前缀是可信锚点：能物理解析就用物理路径，否则退回词法路径。
    ;; @workspace 记号 ≡ 主工作区根（cwd），与 "." 等价但更显式。
    (define (prefix-path raw cwd)
      (let* ((expanded0 (expand-tmpdir raw))
             (expanded (if (string=? expanded0 "@workspace") "." expanded0))
            ) ;
        (or (physical-path expanded cwd) (resolve-against expanded cwd))
      ) ;let*
    ) ;define

    ;; Windows 权限路径别名规范化：把 POSIX/MSYS 风格路径解析为真实绝对路径，
    ;; 供 Guard 权限匹配使用。仅在权限层生效，不改写原始 AST 或执行 argv。
    ;; /tmp 与 /tmp/... → 以 sh-ensure-tmp! 补全后 TMP 的真实值拼接（属于
    ;;   使用 TMP 语义，缺失时按需 putenv）；
    ;; /a 与 /a/... → A:/ 与 A:/...（全部 ASCII 字母盘符，输入大小写不敏感）；
    ;; 其余路径（含 Windows 原生、相对路径、/abc、/1、/tmpfoo 等）原样返回。
    ;; 非 Windows 原样返回。
    (define (windows-drive-path? s)
      (and (string? s)
        (>= (string-length s) 2)
        (char=? (string-ref s 0) #\/)
        (char-alphabetic? (string-ref s 1))
        (or (= (string-length s) 2) (char=? (string-ref s 2) #\/))
      ) ;and
    ) ;define

    (define (tmp-prefix? s)
      (let ((lower (string-downcase s)))
        (or (string=? lower "/tmp") (string-starts? lower "/tmp/"))
      ) ;let
    ) ;define

    (define (normalize-windows-permission-path s)
      (if (not (os-windows?))
        s
        (cond
         ((tmp-prefix? s)
          (sh-ensure-tmp!)
          (string-append (sh-tmp-dir) (substring s 4 (string-length s)))
         ) ;
         ((windows-drive-path? s)
          (string-append (string (char-upcase (string-ref s 1)) #\:)
            (if (> (string-length s) 2) (substring s 2 (string-length s)) "/")
          ) ;string-append
         ) ;
         (else s)
        ) ;cond
      ) ;if
    ) ;define

  ) ;begin
) ;define-library
