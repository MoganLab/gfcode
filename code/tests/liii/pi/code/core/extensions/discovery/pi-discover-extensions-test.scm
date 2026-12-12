;; pi-discover-extensions
;; 发现内置、用户级 ~/.gf/gfcode 与项目级 .gf/gfcode 的 library 扩展。
;;
;; 语法
;; ----
;; (pi-discover-extensions . options)
;;
;; 参数
;; ----
;; options : 关键字参数（:builtin-dir / :cwd / :include-builtin?）
;;
;; 返回值
;; ----
;; list
;; 同名仲裁后的 library 扩展描述符列表。
;; 多文件扩展包（gfcode/<dir>/ 内含 index.scm）只返回 index.scm 入口，
;; 同目录其余 .scm 视为内部子库，不作为独立扩展。

(import (scheme base)
  (scheme process-context)
  (liii check)
  (liii list)
  (liii string)
  (liii path)
  (liii os)
  (liii shutil)
  (liii subprocess)
  (liii pi code core extensions discovery)
) ;import

(check-set-mode! 'report-failed)

;; PI_BUILTIN_EXTENSIONS_DIR 显式指定时内置层只用该目录（隔离语义），
;; 本文件验证默认发现行为（含源码树 domain 扫描），故先解除该变量，
;; 测试结束后恢复，避免影响其它测试文件。

(define %saved-builtin-env
  (get-environment-variable "PI_BUILTIN_EXTENSIONS_DIR")
) ;define
(unsetenv "PI_BUILTIN_EXTENSIONS_DIR")

(define %FIX (path->string (path-resolve "code/tests/fixtures")))

(define (%entry-name entry)
  (cdr (assq 'name entry))
) ;define

(define (%probe-source name)
  (string-append "(define-library (gfcode " name ")\n"
    "  (import (scheme base)) (export extension)\n"
    "  (begin (define (extension api) \"" name "\"))))\n"
  ) ;string-append
) ;define

;; 1. 项目级 .gf/gfcode 扩展被发现。
(let* ((root (path-join (path-temp-dir) "pi-discover-library-project"))
       (dir (path-join root ".gf" "gfcode"))
       (file (path-join dir "proj-ext.scm"))
      ) ;
  (path-mkdir dir :parents #t :exist-ok #t)
  (path-write-text file (%probe-source "proj-ext"))
  (let ((result (pi-discover-extensions :cwd (path->string root) :builtin-dir %FIX)))
    (check-true
      (and
        (find (lambda (entry) (equal? (%entry-name entry) '(gfcode proj-ext))) result)
        #t
      ) ;and
    ) ;check-true
  ) ;let
  (rmtree (path->string root) #t)
) ;let*

;; 2. 项目级同名扩展覆盖用户级扩展。
(let* ((root (path-join (path-temp-dir) "pi-discover-library-override"))
       (home (path-join root "home"))
       (project (path-join root "project"))
       (user-dir (path-join home ".gf" "gfcode"))
       (project-dir (path-join project ".gf" "gfcode"))
       (saved-home (get-environment-variable "HOME"))
       (saved-profile (get-environment-variable "USERPROFILE"))
       (saved-gf (get-environment-variable "GF_CONFIG_DIR"))
       (saved-pi (get-environment-variable "PI_CODING_AGENT_DIR"))
      ) ;
  (path-mkdir user-dir :parents #t :exist-ok #t)
  (path-mkdir project-dir :parents #t :exist-ok #t)
  (path-write-text (path-join user-dir "shared.scm") (%probe-source "shared"))
  (path-write-text (path-join project-dir "shared.scm") (%probe-source "shared"))
  (putenv "HOME" (path->string home))
  (when (os-windows?)
    (putenv "USERPROFILE" (path->string home))
  ) ;when
  (unsetenv "GF_CONFIG_DIR")
  (unsetenv "PI_CODING_AGENT_DIR")
  (let* ((entries (pi-discover-extensions :cwd (path->string project) :builtin-dir %FIX))
         (matches
           (filter (lambda (entry) (equal? (%entry-name entry) '(gfcode shared))) entries)
         ) ;matches
        ) ;
    (check (length matches) => 1)
    (check (cdr (assq 'path (car matches)))
      =>
      (string-replace (path->string (path-resolve (path-join project-dir "shared.scm")))
        "\\"
        "/"
      ) ;string-replace
    ) ;check
  ) ;let*
  (if saved-home (putenv "HOME" saved-home) (unsetenv "HOME"))
  (when (os-windows?)
    (if saved-profile (putenv "USERPROFILE" saved-profile) (unsetenv "USERPROFILE"))
  ) ;when
  (if saved-gf (putenv "GF_CONFIG_DIR" saved-gf) (unsetenv "GF_CONFIG_DIR"))
  (if saved-pi
    (putenv "PI_CODING_AGENT_DIR" saved-pi)
    (unsetenv "PI_CODING_AGENT_DIR")
  ) ;if
  (rmtree (path->string root) #t)
) ;let*

;; 3. include-builtin? #f 时不返回内置 fixture。
(let ((result (pi-discover-extensions
                :builtin-dir      (path-join (path %FIX) "gfcode")
                :include-builtin? #f
                :cwd              (path->string (path-temp-dir))
              ) ;pi-discover-extensions
      ) ;result
     ) ;
  (check-false
    (and
      (find (lambda (entry) (equal? (%entry-name entry) '(gfcode valid-ext1))) result)
      #t
    ) ;and
  ) ;check-false
) ;let

;; 4. 源码树 domain 根下的 gfcode/<name>/index.scm 作为内置扩展被发现，
;;    库名为 (gfcode <name> index)。
(let* ((root (path-join (path-temp-dir) "pi-discover-domain-builtin"))
       (ext-dir (path-join root "gfcode" "domain-ext"))
       (file (path-join ext-dir "index.scm"))
       (saved-load-path *load-path*)
      ) ;
  (path-mkdir ext-dir :parents #t :exist-ok #t)
  (path-write-text file
    (string-append "(define-library (gfcode domain-ext index)\n"
      "  (import (scheme base)) (export extension)\n"
      "  (begin (define (extension api) \"domain-ext\"))))\n"
    ) ;string-append
  ) ;path-write-text
  (set! *load-path* (cons (path->string root) *load-path*))
  (let* ((entries (pi-discover-extensions :cwd (path->string (path-temp-dir))))
         (found
           (find (lambda (entry) (equal? (%entry-name entry) '(gfcode domain-ext
                                                                index)))
             entries
           ) ;find
         ) ;found
        ) ;
    (check-true (and found #t))
    (check (cdr (assq 'path found))
      =>
      (string-replace (path->string (path-resolve file)) "\\" "/")
    ) ;check
  ) ;let*
  (set! *load-path* saved-load-path)
  (rmtree (path->string root) #t)
) ;let*

;; 4b. 项目仓库根目录（名为 gfcode 且含 gfproject.json）不得被当作扩展目录。
;;     复现：load-path 含项目仓库的父目录（如 "." 解析到 ~/git）时，
;;     会发现 ~/git/gfcode 这类包源码树；其下 .scm 声明为 (liii pi ...)
;;     而非 (gfcode ...)，被误扫会导致大量 "failed to load extension" 警告。
(let* ((parent (path-join (path-temp-dir) "pi-discover-project-root-parent"))
       (repo (path-join parent "gfcode"))
       (marker (path-join repo "gfproject.json"))
       (src-file (path-join repo "agent" "liii" "pi" "agent" "budget.scm"))
       (saved-load-path *load-path*)
      ) ;
  (path-mkdir (path-parent src-file) :parents #t :exist-ok #t)
  (path-write-text marker "{\"package\":{\"name\":\"fake\"}}")
  (path-write-text src-file
    (string-append "(define-library (liii pi agent budget)\n"
      "  (import (scheme base)) (export extension)\n"
      "  (begin (define (extension api) \"should-not-load\"))))\n"
    ) ;string-append
  ) ;path-write-text
  (set! *load-path* (cons (path->string parent) *load-path*))
  (let ((entries (pi-discover-extensions :cwd (path->string (path-temp-dir)) :builtin-dir %FIX)
        ) ;entries
       ) ;
    (check-false
      (and
        (find (lambda (entry)
                (equal? (%entry-name entry) '(gfcode agent liii pi agent budget))
              ) ;lambda
          entries
        ) ;find
        #t
      ) ;and
    ) ;check-false
  ) ;let
  (set! *load-path* saved-load-path)
  (rmtree (path->string parent) #t)
) ;let*

;; 4c. gfproject.json 声明的 domain 根下存在 gfcode/<域名>/ 时，该 gfcode/
;;     是 domain 内部库子树（如 app/gfcode/app/...），不得被当作扩展目录；
;;     声明为 domain 但 gfcode/ 下是包名不同的扩展包（如 web-search/）仍扫描。
(let* ((root (path-join (path-temp-dir) "pi-discover-declared-domain"))
       (marker (path-join root "gfproject.json"))
       (dom-dir (path-join root "appdom" "gfcode" "appdom"))
       (ext-dir (path-join root "extdom" "gfcode" "some-ext"))
       (saved-load-path *load-path*)
      ) ;
  (path-mkdir dom-dir :parents #t :exist-ok #t)
  (path-mkdir ext-dir :parents #t :exist-ok #t)
  (path-write-text marker
    "{\"domains\":{\"appdom\":{\"root\":\"appdom/\"},\"extdom\":{\"root\":\"extdom/\"}}}"
  ) ;path-write-text
  (path-write-text (path-join dom-dir "lib.scm")
    (string-append "(define-library (gfcode appdom lib)\n"
      "  (import (scheme base)) (export extension)\n"
      "  (begin (define (extension api) \"should-not-load\"))))\n"
    ) ;string-append
  ) ;path-write-text
  (path-write-text (path-join ext-dir "index.scm")
    (string-append "(define-library (gfcode some-ext index)\n"
      "  (import (scheme base)) (export extension)\n"
      "  (begin (define (extension api) \"some-ext\"))))\n"
    ) ;string-append
  ) ;path-write-text
  (set! *load-path*
    (append (list (path->string (path-join root "appdom"))
              (path->string (path-join root "extdom"))
            ) ;list
      *load-path*
    ) ;append
  ) ;set!
  (let ((entries (pi-discover-extensions :cwd (path->string root) :builtin-dir %FIX)))
    (check-false
      (and
        (find (lambda (e) (equal? (%entry-name e) '(gfcode appdom lib))) entries)
        #t
      ) ;and
    ) ;check-false
    (check-true
      (and
        (find (lambda (e) (equal? (%entry-name e) '(gfcode some-ext index))) entries)
        #t
      ) ;and
    ) ;check-true
  ) ;let
  (set! *load-path* saved-load-path)
  (rmtree (path->string root) #t)
) ;let*

;; 5. 多文件扩展包只收录 index.scm 入口，同目录内部子库不作为扩展。
(let* ((root (path-join (path-temp-dir) "pi-discover-package-siblings"))
       (ext-dir (path-join root "gfcode" "pkg-ext"))
       (index-file (path-join ext-dir "index.scm"))
       (helper-file (path-join ext-dir "helper.scm"))
       (saved-load-path *load-path*)
      ) ;
  (path-mkdir ext-dir :parents #t :exist-ok #t)
  (path-write-text index-file
    (string-append "(define-library (gfcode pkg-ext index)\n"
      "  (import (scheme base)) (export extension)\n"
      "  (begin (define (extension api) \"pkg-ext\"))))\n"
    ) ;string-append
  ) ;path-write-text
  (path-write-text helper-file
    (string-append "(define-library (gfcode pkg-ext helper)\n"
      "  (import (scheme base)) (export helper)\n"
      "  (begin (define (helper) 1))))\n"
    ) ;string-append
  ) ;path-write-text
  (set! *load-path* (cons (path->string root) *load-path*))
  (let* ((entries (pi-discover-extensions :cwd (path->string (path-temp-dir))))
         (pkg-entries
           (filter
             (lambda (entry)
               (let ((name (%entry-name entry)))
                 (and (>= (length name) 2) (eq? (cadr name) 'pkg-ext))
               ) ;let
             ) ;lambda
             entries
           ) ;filter
         ) ;pkg-entries
        ) ;
    (check (length pkg-entries) => 1)
    (check (%entry-name (car pkg-entries)) => '(gfcode pkg-ext index))
    (check (cdr (assq 'path (car pkg-entries)))
      =>
      (string-replace (path->string (path-resolve index-file)) "\\" "/")
    ) ;check
  ) ;let*
  (set! *load-path* saved-load-path)
  (rmtree (path->string root) #t)
) ;let*

;; 6. 用户级目录包含未解析项时安全跳过，绝不崩溃
(let* ((sandbox (path-join (path-temp-dir) "pi-discover-safe-sandbox"))
       (home (path-join sandbox "home"))
       (gfcode-dir (path-join home ".gf" "gfcode"))
       (saved-home (get-environment-variable "HOME"))
       (saved-profile (get-environment-variable "USERPROFILE"))
       (saved-gf (get-environment-variable "GF_CONFIG_DIR"))
       (saved-pi (get-environment-variable "PI_CODING_AGENT_DIR"))
      ) ;
  (path-mkdir gfcode-dir :parents #t :exist-ok #t)
  (putenv "HOME" (path->string home))
  (when (os-windows?)
    (putenv "USERPROFILE" (path->string home))
  ) ;when
  (putenv "GF_CONFIG_DIR" (path->string (path-join home ".gf" "agent")))
  (putenv "PI_CODING_AGENT_DIR" (path->string (path-join home ".gf" "agent")))
  (let ((result (pi-discover-extensions :cwd (path->string (path-temp-dir)) :builtin-dir %FIX)
        ) ;result
       ) ;
    (check-true (list? result))
    (check-true (every pair? result))
  ) ;let
  (if saved-home (putenv "HOME" saved-home) (unsetenv "HOME"))
  (if saved-profile (putenv "USERPROFILE" saved-profile) (unsetenv "USERPROFILE"))
  (if saved-gf (putenv "GF_CONFIG_DIR" saved-gf) (unsetenv "GF_CONFIG_DIR"))
  (if saved-pi
    (putenv "PI_CODING_AGENT_DIR" saved-pi)
    (unsetenv "PI_CODING_AGENT_DIR")
  ) ;if
  (rmtree (path->string sandbox) #t)
) ;let*

;; 7. 软链接到用户级扩展目录的扩展包被正确发现
(let* ((sandbox (path-join (path-temp-dir) "pi-discover-link-sandbox"))
       (home (path-join sandbox "home"))
       (gfcode-dir (path-join home ".gf" "gfcode"))
       (ext-src (path-join sandbox "sources" "linked-plugin"))
       (link-target (path-join gfcode-dir "linked-plugin"))
       (saved-home (get-environment-variable "HOME"))
       (saved-profile (get-environment-variable "USERPROFILE"))
       (saved-gf (get-environment-variable "GF_CONFIG_DIR"))
       (saved-pi (get-environment-variable "PI_CODING_AGENT_DIR"))
      ) ;
  (path-mkdir gfcode-dir :parents #t :exist-ok #t)
  (path-mkdir ext-src :parents #t :exist-ok #t)
  (path-write-text (path-join ext-src "index.scm")
    (%probe-source "linked-plugin")
  ) ;path-write-text
  (catch #t
    (lambda ()
      (when (not (os-windows?))
        (run (list "ln" "-s" (path->string ext-src) (path->string link-target)))
      ) ;when
    ) ;lambda
    (lambda _ #f)
  ) ;catch
  (putenv "HOME" (path->string home))
  (when (os-windows?)
    (putenv "USERPROFILE" (path->string home))
  ) ;when
  (putenv "GF_CONFIG_DIR" (path->string (path-join home ".gf" "agent")))
  (putenv "PI_CODING_AGENT_DIR" (path->string (path-join home ".gf" "agent")))
  (when (path-exists? link-target)
    (let* ((result (pi-discover-extensions :cwd (path->string (path-temp-dir)) :builtin-dir %FIX)
           ) ;result
           (found
             (find (lambda (e) (equal? (%entry-name e) '(gfcode linked-plugin
                                                          index)))
               result
             ) ;find
           ) ;found
          ) ;
      (check-true (pair? found))
      (check (cdr (assq 'name found)) => '(gfcode linked-plugin index))
    ) ;let*
  ) ;when
  (if saved-home (putenv "HOME" saved-home) (unsetenv "HOME"))
  (if saved-profile (putenv "USERPROFILE" saved-profile) (unsetenv "USERPROFILE"))
  (if saved-gf (putenv "GF_CONFIG_DIR" saved-gf) (unsetenv "GF_CONFIG_DIR"))
  (if saved-pi
    (putenv "PI_CODING_AGENT_DIR" saved-pi)
    (unsetenv "PI_CODING_AGENT_DIR")
  ) ;if
  (rmtree (path->string sandbox) #t)
) ;let*

;; 8. --no-guard 置位后，discovery 过滤掉内置 guard 扩展，
;;    其它扩展不受影响。guard 入口固定为 (gfcode guard index)。
(let* ((root (path-join (path-temp-dir) "pi-discover-no-guard"))
       (ext-dir (path-join root "gfcode" "guard"))
       (other-dir (path-join root "gfcode" "other-ext"))
       (index-file (path-join ext-dir "index.scm"))
       (saved-load-path *load-path*)
      ) ;
  (path-mkdir ext-dir :parents #t :exist-ok #t)
  (path-mkdir other-dir :parents #t :exist-ok #t)
  (path-write-text index-file
    (string-append "(define-library (gfcode guard index)\n"
      "  (import (scheme base)) (export extension)\n"
      "  (begin (define (extension api) \"guard\"))))\n"
    ) ;string-append
  ) ;path-write-text
  (path-write-text (path-join other-dir "index.scm")
    (string-append "(define-library (gfcode other-ext index)\n"
      "  (import (scheme base)) (export extension)\n"
      "  (begin (define (extension api) \"other-ext\"))))\n"
    ) ;string-append
  ) ;path-write-text
  (set! *load-path* (cons (path->string root) *load-path*))
  ;; 默认：guard 扩展被发现。
  (let* ((entries (pi-discover-extensions :cwd (path->string (path-temp-dir))))
         (found
           (find (lambda (e) (equal? (%entry-name e) '(gfcode guard index))) entries)
         ) ;found
        ) ;
    (check-true (and found #t))
  ) ;let*
  ;; 置位 --no-guard：guard 被过滤，其它扩展仍被发现。
  (pi-disable-guard!)
  (let* ((entries (pi-discover-extensions :cwd (path->string (path-temp-dir))))
         (guard-found
           (find (lambda (e) (equal? (%entry-name e) '(gfcode guard index))) entries)
         ) ;guard-found
         (other-found
           (find (lambda (e) (equal? (%entry-name e) '(gfcode other-ext index))) entries)
         ) ;other-found
        ) ;
    (check-true (pi-guard-disabled?))
    (check-false (and guard-found #t))
    (check-true (and other-found #t))
  ) ;let*
  (set! *load-path* saved-load-path)
  (rmtree (path->string root) #t)
) ;let*

(if %saved-builtin-env
  (putenv "PI_BUILTIN_EXTENSIONS_DIR" %saved-builtin-env)
  (unsetenv "PI_BUILTIN_EXTENSIONS_DIR")
) ;if

(check-report)
