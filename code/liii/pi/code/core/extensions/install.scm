;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi code core extensions install)
  (import (scheme base)
    (scheme char)
    (liii string)
    (liii list)
    (liii path)
    (liii os)
    (liii subprocess)
    (liii error)
    (liii either)
    (liii pi code core tools read)
    (liii pi code core failure)
  ) ;import
  (export pi-valid-extension-name? pi-resolve-install-target
    pi-install-extension pi-uninstall-extension pi-resolve-link-source
    pi-link-extension
  ) ;export
  (begin

    (define (pi-valid-extension-name? name)
      (and (string? name)
        (not (string-null? name))
        (string-every (lambda (ch)
                        (or (char-alphabetic? ch) (char-numeric? ch) (char=? ch #\-) (char=? ch #\_))
                      ) ;lambda
          name
        ) ;string-every
      ) ;and
    ) ;define

    (define (pi-resolve-install-target name . opts)
      (unless (string? name)
        (type-error "pi-resolve-install-target: name must be a string")
      ) ;unless
      (unless (pi-valid-extension-name? name)
        (value-error (string-append "Invalid extension name: " name))
      ) ;unless
      (let* ((local? (pi-keyword-value :local? opts #f))
             (agent-dir (path (pi-keyword-value :agent-dir opts (pi-get-agent-dir))))
             (cwd-dir (pi-keyword-value :cwd opts (getcwd)))
             (user-root (if (string=? (path-name agent-dir) "agent") (path-parent agent-dir) agent-dir)
             ) ;user-root
             (base-dir (if local?
                         (path-join (path cwd-dir) ".gf" "gfcode")
                         (path-join user-root "gfcode")
                       ) ;if
             ) ;base-dir
             (target-path (path-join base-dir (string-append name ".scm")))
            ) ;
        (path->string (path-resolve target-path))
      ) ;let*
    ) ;define

    ;; 链接目标 = 安装目标去掉 .scm 后缀（单文件目标为 <name>.scm，
    ;; 链接目标为同名目录 <name>）。
    (define (%link-target name opts)
      (let* ((target (apply pi-resolve-install-target name opts))
             (len (string-length target))
            ) ;
        (substring target 0 (- len 4))
      ) ;let*
    ) ;define

    ;; 解析本地扩展目录，返回 (cons name source-dir)。
    ;; 优先级：包目录 gfcode/<name>/index.scm > 单文件 <name>.scm。
    (define (pi-resolve-link-source dir)
      (let ((p (path dir)))
        (unless (and (path-exists? p) (path-dir? p))
          (value-error (string-append "Link source is not a directory: " (path->string p))
          ) ;value-error
        ) ;unless
        (let* ((pkg-root (path-join p "gfcode")) (pkg-name (%find-package-name pkg-root)))
          (if pkg-name
            (cons pkg-name (path->string (path-resolve (path-join pkg-root pkg-name))))
            (let ((single (%find-single-file p)))
              (if single
                (cons single (path->string (path-resolve p)))
                (value-error (string-append "No extension found in "
                               (path->string p)
                               ": expected gfcode/<name>/index.scm or <name>.scm"
                             ) ;string-append
                ) ;value-error
              ) ;if
            ) ;let
          ) ;if
        ) ;let*
      ) ;let
    ) ;define

    (define (%find-package-name pkg-root)
      (if (and (path-exists? pkg-root) (path-dir? pkg-root))
        (let loop
          ((names (vector->list (path-list pkg-root))))
          (cond ((null? names) #f)
                ((%package-entry? pkg-root (car names)) (car names))
                (else (loop (cdr names)))
          ) ;cond
        ) ;let
        #f
      ) ;if
    ) ;define

    (define (%package-entry? pkg-root name)
      (and (pi-valid-extension-name? name)
        (let ((entry (path-join pkg-root name "index.scm")))
          (and (path-exists? entry) (path-file? entry))
        ) ;let
      ) ;and
    ) ;define

    (define (%find-single-file p)
      (let loop
        ((names (vector->list (path-list p))))
        (cond ((null? names) #f)
              ((%single-entry? (car names))
               (substring (car names) 0 (- (string-length (car names)) 4))
              ) ;
              (else (loop (cdr names)))
        ) ;cond
      ) ;let
    ) ;define

    (define (%single-entry? name)
      (and (string-ends? name ".scm")
        (not (string=? name "index.scm"))
        (pi-valid-extension-name? (substring name 0 (- (string-length name) 4)))
      ) ;and
    ) ;define

    ;; 建目录链接：Windows 用 mklink /J（junction，免管理员/开发者模式），
    ;; Unix 用 ln -s。Windows 必须用原生反斜杠路径：mklink 会把正斜杠
    ;; 路径段（如 /Users）误判为命令行开关。
    (define (%make-dir-link src dst)
      (let* ((src-str (path->string (path-resolve (path src))))
             (dst-str (path->string (path-resolve (path dst))))
             (cmd (if (os-windows?)
                    (list "cmd" "/c" "mklink" "/J" dst-str src-str)
                    (list "ln" "-s" src-str dst-str)
                  ) ;if
             ) ;cmd
            ) ;
        (let ((res (run-either cmd :timeout 30 :stdout 'capture :stderr 'capture)))
          (unless (either-right? res)
            (error 'install-error
              (string-append "Failed to link extension: "
                (pi-command-failure-detail (to-left res))
              ) ;string-append
            ) ;error
          ) ;unless
        ) ;let
      ) ;let*
    ) ;define

    ;; 把本地扩展目录链接到用户级 ~/.gf/gfcode/<name> 或项目级
    ;; {cwd}/.gf/gfcode/<name>（:local? #t），供开发联调。
    ;; 返回链接目标路径字符串；目标已存在时报错。
    (define (pi-link-extension dir . opts)
      (let* ((resolved (pi-resolve-link-source dir))
             (name (car resolved))
             (src (cdr resolved))
             (target (%link-target name opts))
            ) ;
        (when (path-exists? (path target))
          (value-error (string-append "Link target already exists: " target))
        ) ;when
        (unless (path-exists? (path-parent (path target)))
          (path-mkdir (path-parent (path target)) :parents #t :exist-ok #t)
        ) ;unless
        (%make-dir-link src target)
        target
      ) ;let*
    ) ;define

    (define (pi-install-extension src-path . opts)
      (unless (string? src-path)
        (type-error "pi-install-extension: path must be a string")
      ) ;unless
      (unless (string-ends? src-path ".scm")
        (value-error (string-append "Source extension must be a .scm file: " src-path))
      ) ;unless
      (let ((src-p (path src-path)))
        (unless (and (path-exists? src-p) (path-file? src-p))
          (value-error (string-append "Source file not found: " src-path))
        ) ;unless
        (let* ((name (path-stem src-p))
               (target (apply pi-resolve-install-target name opts))
               (target-p (path target))
               (force? (pi-keyword-value :force? opts #f))
              ) ;
          (when (string=? (path->string (path-resolve src-p))
                  (path->string (path-resolve target-p))
                ) ;string=?
            (value-error (string-append "Source and target are the same file: " target))
          ) ;when
          (when (and (path-exists? target-p) (not force?))
            (value-error (string-append "Extension already exists: "
                           target
                           " (use --force to overwrite)"
                         ) ;string-append
            ) ;value-error
          ) ;when
          (unless (path-exists? (path-parent target-p))
            (path-mkdir (path-parent target-p) :parents #t :exist-ok #t)
          ) ;unless
          (unless (path-copy src-p target-p)
            (error 'install-error (string-append "Failed to copy extension to " target))
          ) ;unless
          target
        ) ;let*
      ) ;let
    ) ;define

    (define (pi-uninstall-extension name-or-path . opts)
      (unless (string? name-or-path)
        (type-error "pi-uninstall-extension: name must be a string")
      ) ;unless
      (let* ((stem (path-stem (path name-or-path)))
             (target (apply pi-resolve-install-target stem opts))
             (target-p (path target))
            ) ;
        (unless (and (path-exists? target-p) (path-file? target-p))
          (value-error (string-append "Extension is not installed: " target))
        ) ;unless
        (path-unlink target-p)
        target
      ) ;let*
    ) ;define

  ) ;begin
) ;define-library
