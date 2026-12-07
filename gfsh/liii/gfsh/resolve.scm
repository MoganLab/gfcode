;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the Apache License, Version 2.0 (the "License");
;; you may not use this file except in compliance with the License.
;; You may obtain a copy of the License at
;;
;; http://www.apache.org/licenses/LICENSE-2.0
;;
;; Unless required by applicable law or agreed to in writing, software
;; distributed under the License is distributed on an "AS IS" BASIS,
;; WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
;; See the License for the specific language governing permissions and
;; limitations under the License.
;;

;; Windows 上 `find` 裸命令名会优先解析到 System32 原生 find.exe
;; （文本过滤工具，语义与 GNU/uutils find 完全不同，参数不兼容直接
;;  误报）。gfsh 是 gfcode 专用的 bash 子集，命令语义以 GNU/coreutils
;; 为准，因此 `find` 在 gfsh 内永远指 GNU/uutils find。
;;
;; 本模块仅在 Windows 上对裸命令名 `find`/`find.exe` 做拦截：按
;; scoop shims → scoop apps → PATH（排除 System32/SysWOW64 原生 find）
;; 的顺序探测 GNU find，命中后用 (run-set! 'find <abs-path>) 缓存，
;; 后续 run/run-either/run-pipe 自动复用；落空则抛 environment-error
;; 并给出 `scoop install main/uutils-findutils` 指引。
;;
;; 设计要点：
;; - 仅 Windows 生效，非 Windows 平台所有函数原样放行，不探测、不注册。
;; - lazy：不在模块加载时探测，首次执行 find 时才触发。
;; - 失败不缓存：用户中途 scoop install 后无需重启会话，下次重新探测。
;; - 显式全路径（含 System32 路径）不拦截，尊重调用者明确意图。
;; - 候选顺序与文件存在性判断均可注入，便于用临时目录伪造 scoop 结构测试。

(define-library (liii gfsh resolve)
  (import (scheme base)
    (scheme char)
    (scheme process-context)
    (srfi srfi-1)
    (srfi srfi-13)
    (liii os)
    (liii path)
    (liii string)
    (liii subprocess)
    (liii gfsh lookup)
  ) ;import
  (export sh-resolve-command-head sh-lookup-find-path sh-find-resolution-message
    sh-find-command-name?
  ) ;export
  (begin

    ;; GNU find 缺失时的统一报错文案（含安装指引），执行路径与查询路径共用。
    (define (sh-find-resolution-message)
      "gfsh: GNU find not found; Windows native find.exe is incompatible. Please run 'scoop install main/uutils-findutils'."
    ) ;define

    ;; 命令名规范化：去路径前缀、折叠大小写、去 Windows 可执行后缀
    ;; （rm.exe 与 rm 等价，PATHEXT 使两者都能执行）。与 state.scm 的
    ;; canonical-command-name 保持一致语义。
    (define (canonical-command-name name)
      (let* ((sep-idx (max (or (string-index-right name #\\) -1)
                        (or (string-index-right name #\/) -1)
                      ) ;max
             ) ;sep-idx
             (base (if (>= sep-idx 0) (substring name (+ sep-idx 1) (string-length name)) name)
             ) ;base
             (lower (string-downcase base))
             (dot (string-index-right lower #\.))
            ) ;
        (if
          (and dot
            (member (substring lower (+ dot 1) (string-length lower))
              '("exe" "cmd" "bat" "com")
            ) ;member
          ) ;and
          (substring lower 0 dot)
          lower
        ) ;if
      ) ;let*
    ) ;define

    ;; 裸命令名判定：不含路径分隔符（且非 Windows 盘符前缀如 C:find）。
    ;; 含路径的视为显式全路径调用，尊重调用者意图，不拦截。
    (define (bare-command-name? name)
      (not
        (or (string-contains? name "/")
          (string-contains? name "\\")
          (and (os-windows?) (> (string-length name) 1) (char=? (string-ref name 1) #\:))
        ) ;or
      ) ;not
    ) ;define

    (define (find-command-name? name)
      (and (string? name)
        (bare-command-name? name)
        (string=? (canonical-command-name name) "find")
      ) ;and
    ) ;define

    ;; 裸名 find 判定，供 builtin.scm 的 type/which 复用。
    (define (sh-find-command-name? name)
      (and (os-windows?) (string? name) (find-command-name? name))
    ) ;define

    ;; scoop 根目录：优先 $SCOOP，缺省回退到 (path-home)/scoop。
    (define (scoop-root env-get)
      (let ((env (env-get "SCOOP")))
        (if (and env (not (string-null? env)))
          env
          (path->string (path-join (path-home) "scoop"))
        ) ;if
      ) ;let
    ) ;define

    ;; 构造 find 候选绝对路径列表（按优先级），不判断存在性。
    ;; scoop-first? 控制是否把 scoop 候选排在 PATH 之前。
    (define (sh-find-candidates . opts)
      (let* ((env-get
               (if (and (pair? opts) (procedure? (car opts))) (car opts) getenv)
             ) ;env-get
             (scoop (scoop-root env-get))
             (shims-find (path->string (path-join (path scoop) "shims" "find.exe")))
             (apps-find (path->string (path-join (path scoop) "apps" "uutils-findutils" "current" "find.exe")
                        ) ;path->string
             ) ;apps-find
            ) ;
        (list shims-find apps-find)
      ) ;let*
    ) ;define

    ;; 判断路径是否位于 Windows 系统目录（System32/SysWOW64），用于
    ;; 在 PATH 搜索结果中排除原生 find.exe。大小写、正反斜杠均兼容。
    (define (sh-native-find-dir? path . opts)
      (let* ((env-get
               (if (and (pair? opts) (procedure? (car opts))) (car opts) getenv)
             ) ;env-get
             (windir (or (env-get "WINDIR") "C:\\Windows"))
             (norm (string-replace (string-downcase path) "/" "\\"))
             (sys32 (string-downcase (string-append windir "\\System32\\")))
             (sys64 (string-downcase (string-append windir "\\SysWOW64\\")))
            ) ;
        (or (string-starts? norm sys32) (string-starts? norm sys64))
      ) ;let*
    ) ;define

    ;; 文件存在且非常规目录（即可执行文件存在）。
    (define (candidate-exists? p)
      (and (path-exists? p) (path-file? p))
    ) ;define

    ;; 在 PATH 中查找 find，排除 System32/SysWOW64 原生 find。
    ;; env-get/get-path-dirs/file-exists? 可注入便于测试。
    (define (find-in-path env-get path-dirs-fn)
      (let ((dirs (path-dirs-fn)))
        (let loop
          ((rem dirs) (acc '()))
          (if (null? rem)
            (reverse acc)
            (let* ((dir (car rem)) (full (path->string (path-join (path dir) "find.exe"))))
              (if (and (candidate-exists? full) (not (sh-native-find-dir? full env-get)))
                (loop (cdr rem) (cons full acc))
                (loop (cdr rem) acc)
              ) ;if
            ) ;let*
          ) ;if
        ) ;let
      ) ;let
    ) ;define

    ;; 默认 PATH 目录拆分（按 os-sep），仅 Windows 会走到这里。
    (define (default-path-dirs)
      (let ((p (getenv "PATH")))
        (if (or (not p) (string-null? p))
          '()
          (filter (lambda (s) (not (string-null? s))) (string-split p (pathsep)))
        ) ;if
      ) ;let
    ) ;define

    ;; 查询 find 的解析路径：命中返回绝对路径字符串，落空返回 #f。
    ;; 不抛异常、不写注册表，供 type/which 查询使用。lazy：每次调用
    ;; 都重新探测（不缓存，因为落空后用户可能中途安装）。
    ;; 执行路径用 sh-resolve-command-head，命中才缓存。
    (define (sh-lookup-find-path . opts)
      (if (not (os-windows?))
        #f
        (let* ((env-get
                 (if (and (pair? opts) (procedure? (car opts))) (car opts) getenv)
               ) ;env-get
               (path-dirs-fn
                 (if (and (pair? opts) (pair? (cdr opts)) (procedure? (cadr opts)))
                   (cadr opts)
                   default-path-dirs
                 ) ;if
               ) ;path-dirs-fn
               (candidates (sh-find-candidates env-get))
               (hit (find candidate-exists? candidates))
              ) ;
          (or hit
            (let ((in-path (find-in-path env-get path-dirs-fn)))
              (and (pair? in-path) (car in-path))
            ) ;let
          ) ;or
        ) ;let*
      ) ;if
    ) ;define

    ;; 执行路径用：解析裸 find 命令头为绝对路径并缓存到注册表。
    ;; 非 Windows 或非 find 头 → 原样返回 head。
    ;; 命中 → (run-set! 'find <path>) 缓存并返回该路径。
    ;; 落空 → 抛 environment-error（含安装指引）。
    ;; resolve-fn 可注入（默认 sh-lookup-find-path），便于测试落空抛错。
    ;;
    ;; 通用裸名命令：Windows 上直接把裸名交给 CreateProcess 做
    ;; PATH+PATHEXT 搜索时，若 PATH 目录里同时存在同名无扩展名脚本
    ;; （如 scoop 生成的 #!/bin/sh shim），CreateProcess 可能命中该
    ;; 脚本而非同名 .cmd/.exe，拉起失败。这里改用与 type 一致的
    ;; PATH+PATHEXT 查找（见 lookup.scm），只生成 PATHEXT 候选、跳过
    ;; 无扩展名脚本，命中后 (run-set! <sym> <abs-path>) 缓存绝对路径，
    ;; 后续直接用绝对路径执行。命中才缓存，落空不缓存（原样返回 head
    ;; 交 CreateProcess 兜底），便于中途安装新命令后下次重探。
    (define (sh-resolve-command-head head . opts)
      (cond ((not (os-windows?)) head)
            ((find-command-name? head)
              (let* ((resolve-fn
                       (if (and (pair? opts) (procedure? (car opts))) (car opts) sh-lookup-find-path)
                     ) ;resolve-fn
                     (cached (run-get 'find))
                    ) ;
                (cond ((path? cached) (path->string cached))
                      ((string? cached) cached)
                      (else
                        (let ((resolved (resolve-fn)))
                          (if resolved
                            (begin
                              (run-set! 'find resolved)
                              resolved
                            ) ;begin
                            (error 'environment-error (sh-find-resolution-message))
                          ) ;if
                        ) ;let
                      ) ;else
                ) ;cond
              ) ;let*
            ) ;find-command-name?
            ((bare-command-name? head)
              (let ((sym (string->symbol head))
                    (cached (run-get (string->symbol head)))
                   ) ;
                (cond ((path? cached) (path->string cached))
                      ((string? cached) cached)
                      (else
                        (let ((resolved (find-executables-in-path head #f)))
                          (if (and (pair? resolved) (string? (car resolved)))
                            (begin
                              (run-set! sym (car resolved))
                              (car resolved)
                            ) ;begin
                            ;; 落空：不缓存，原样返回交 CreateProcess 兜底
                            head
                          ) ;if
                        ) ;let
                      ) ;else
                ) ;cond
              ) ;let
            ) ;bare-command-name?
            (else head)
      ) ;cond
    ) ;define

  ) ;begin
) ;define-library
