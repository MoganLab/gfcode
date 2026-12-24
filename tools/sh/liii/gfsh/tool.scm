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
;; See the License for the specific language governing permissions and limitations
;; under the License.
;;

(define-library (liii gfsh tool)
  (import (scheme base)
    (scheme process-context)
    (scheme file)
    (scheme read)
    (scheme write)
    (liii os)
    (liii path)
    (liii string)
    (liii goldfmt stem)
    (liii gfsh parser)
    (liii gfsh stem)
    (liii gfsh eval)
    (liii gfsh state)
  ) ;import
  (export gfsh-main sh-ensure-home! run-gfsh-cli run-gfsh-cli-safely main)
  (begin

    ;; Windows 原生环境没有 HOME，只有 USERPROFILE。进入 gfsh 时补齐
    ;; HOME（已有非空值则不覆盖），本进程及派生的子进程都继承它，
    ;; 规避外部工具（git/ssh/python 等）依赖 HOME 导致的执行问题。
    ;; POSIX 不改动；USERPROFILE 也缺失时保持现状，由调用方报错。
    (define (sh-ensure-home!)
      (when (os-windows?)
        (let ((home (getenv "HOME")) (profile (getenv "USERPROFILE")))
          (when (and (or (not home) (string=? home "")) profile (not (string=? profile "")))
            (putenv "HOME" profile)
          ) ;when
        ) ;let
      ) ;when
      (getenv "HOME")
    ) ;define

    ;; 跳过命令行里的 "sh" / "sh.exe" 子命令前缀（或 gf run liii.gfsh.tool），
    ;; 返回真正的 gf sh 参数列表。
    (define (strip-sh-prefix args)
      (cond
       ((and (pair? args)
          (or (string=? (car args) "sh") (string=? (car args) "sh.exe"))
        ) ;and
        (cdr args)
       ) ;
       ((and (pair? args)
          (string=? (car args) "run")
          (pair? (cdr args))
          (string=? (cadr args) "liii.gfsh.tool")
        ) ;and
        (cddr args)
       ) ;
       (else args)
      ) ;cond
    ) ;define

    (define (ast->string ast)
      (let ((p (open-output-string)))
        (write ast p)
        (get-output-string p)
      ) ;let
    ) ;define

    (define (handle-convert src dst)
      (cond
       ((string-ends? src ".bash")
        (let* ((bash-text (path-read-text src))
               (stem (bash->sh-stem bash-text))
               (fmt-stem-str (format-stem-string (ast->string stem)))
              ) ;
          (if dst
            (begin
              (path-write-text dst fmt-stem-str)
              0
            ) ;begin
            (begin
              (display fmt-stem-str)
              (newline)
              0
            ) ;begin
          ) ;if
        ) ;let*
       ) ;
       ((or (string-ends? src ".sh.stem") (string-ends? src ".stem"))
        (let* ((stem (call-with-input-file src sh-stem-read-all))
               (bash-text (sh-stem->bash stem))
              ) ;
          (if dst
            (begin
              (path-write-text dst (string-append bash-text "\n"))
              0
            ) ;begin
            (begin
              (display bash-text)
              (newline)
              0
            ) ;begin
          ) ;if
        ) ;let*
       ) ;
       (else (display (string-append "gfsh error: unsupported file format for --convert: " src "\n")
             ) ;display
         1
       ) ;else
      ) ;cond
    ) ;define

    (define (run-gfsh-cli args)
      (cond ((null? args)
             (display "Usage: gf sh [--convert src [dst]] | [script.sh.stem] | [-c \"command\"]\n"
             ) ;display
             0
            ) ;
            ((member (car args) '("-h" "--help"))
             (display "gf sh - Goldfish Shell CLI tool\n")
             (display "Usage:\n")
             (display "  gf sh --convert <src> [dst]    Convert between .bash and .sh.stem\n"
             ) ;display
             (display "  gf sh <script.sh.stem>         Execute stem script file\n")
             (display "  gf sh <script.bash>         Convert and execute bash script file\n")
             (display "  gf sh -c \"<bash command>\"      Execute inline bash command\n")
             0
            ) ;
            ((string=? (car args) "--convert")
             (if (< (length args) 2)
               (begin
                 (display "gfsh error: --convert requires a source file\n")
                 1
               ) ;begin
               (let ((src (cadr args)) (dst (if (> (length args) 2) (caddr args) #f)))
                 (handle-convert src dst)
               ) ;let
             ) ;if
            ) ;
            ((string=? (car args) "-c")
             (if (< (length args) 2)
               (begin
                 (display "gfsh error: -c requires a command string\n")
                 1
               ) ;begin
               (sh-stem-eval (bash->sh-stem (cadr args)))
             ) ;if
            ) ;
            ((or (string-ends? (car args) ".sh.stem") (string-ends? (car args) ".stem"))
             (sh-stem-eval-file (car args))
            ) ;
            ((string-starts? (car args) "(")
             ;; 以 ( 开头优先按 stem 节点读；bash 子 shell 文本（如
             ;; "( echo A; echo B )"）不是合法 S-exp，read 失败时回退
             ;; bash 解析，不再直接抛 read-error 崩溃。
             (let ((stem (guard (e (#t #f)) (read (open-input-string (car args))))))
               (if (and (pair? stem) (symbol? (car stem)))
                 (sh-stem-eval stem)
                 (sh-stem-eval (bash->sh-stem (string-join args " ")))
               ) ;if
             ) ;let
            ) ;
            ((and (string-ends? (car args) ".bash") (file-exists? (car args)))
             ;; gf sh xxx.bash：先读取文件内容，转换为 sh-stem，再执行。
             (sh-stem-eval (bash->sh-stem (path-read-text (car args))))
            ) ;
            (else
              ;; 否则把全部参数合并为内联 bash 命令解析执行，
              ;; 不得静默丢弃首参数之外的词（gf sh echo hi 的 hi）。
              (sh-stem-eval (bash->sh-stem (string-join args " ")))
            ) ;else
      ) ;cond
    ) ;define

    ;; CLI 入口统一兜底：文件不存在、解析失败等异常转为单行可读
    ;; 错误（写 *stderr*，避免 Windows 宿主 current-error-port 的
    ;; 退出码 127 问题）+ 退出码 1，不把 Scheme 栈轨迹砸给用户。
    ;; run-gfsh-cli 本身不兜底，security-error 等拦截语义对调用方保持可感知。
    ;; 所有执行入口（gfsh-main 与 gf pi bash 工具直调）都经这里，
    ;; HOME 补齐放在此处而非仅 gfsh-main，保证每条路径都生效。
    ;; 原始命令文本用于 MSYS 重定向报错时构造改写命令：从 args 中恢复
    ;; 用户输入的 bash 文本（-c 取字面量，其余分支合并参数）。
    (define (gfsh-command-text args)
      (cond ((and (pair? args) (string=? (car args) "-c") (pair? (cdr args)))
             (cadr args)
            ) ;
            ((and (pair? args)
                  (or (string-ends? (car args) ".sh.stem")
                      (string-ends? (car args) ".stem")
                      (string-ends? (car args) ".bash"))
             )
             #f
            ) ;
            (else (string-join args " "))
      ) ;cond
    ) ;define

    ;; MSYS 重定向报错识别：从 error 文案中提取被拦截的 MSYS target，
    ;; 再用原始命令文本替换出可执行改写命令。能生成时返回改写文本，否则 #f。
    ;; s7 symbol-first error 不携带可达 irritants，故改从文案解析 target。
    (define (gfsh-msys-rewrite e cmd-text)
      (let ((msg (if (error-object? e) (error-object-message e) e)))
        (let ((target (sh-msys-error-target msg)))
          (and target
            (sh-msys-drive-path? target)
            (sh-msys-rewrite-command cmd-text target)
          ) ;and
        ) ;let
      ) ;let
    ) ;define

    (define (run-gfsh-cli-safely args)
      (sh-ensure-home!)
      (let ((cmd-text (gfsh-command-text args)))
        (guard
          (e
           (#t
             (let ((msg (if (error-object? e) (error-object-message e) e)))
               (unless (and (string? msg) (string-starts? msg "gfsh: "))
                 (display "gfsh error: " *stderr*)
               ) ;unless
               (display msg *stderr*)
               (let ((rewrite (gfsh-msys-rewrite e cmd-text)))
                 (when rewrite
                   (display "\nplease use the rewritten command:\n" *stderr*)
                   (display rewrite *stderr*)
                 ) ;when
               ) ;let
             ) ;let
             (newline *stderr*)
             1
           ) ;
          ) ;e
          (run-gfsh-cli args)
        ) ;guard
      ) ;let
    ) ;define

    (define (gfsh-main)
      (run-gfsh-cli-safely (strip-sh-prefix (cdr (command-line))))
    ) ;define

    ;; gf 子命令入口：gf 加载本库后在 rootlet 调用 main。
    ;; 命令行形如 ("gf.exe" "sh" "args" ...)，去掉程序名与 "sh" 前缀后分派。
    (define (main)
      (exit (gfsh-main))
    ) ;define

  ) ;begin
) ;define-library
