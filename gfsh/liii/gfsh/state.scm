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

(define-library (liii gfsh state)
  (import (scheme base) (scheme char) (srfi srfi-13) (liii os) (liii string))
  (export sh-var-set! sh-var-ref sh-expand-arg sh-check-safety!
    sh-msys-drive-path? sh-msys-suggest
  ) ;export
  (begin

    (define *sh-variables* '())

    (define (var-char? c)
      (or (char-alphabetic? c) (char-numeric? c) (char=? c #\_))
    ) ;define

    ;; 变量名必须是合法环境变量名：首字符字母/下划线，后续字母/
    ;; 数字/下划线。非法名（如 BAD=KEY）putenv 跨平台行为未定义。
    (define (valid-var-name? key)
      (and (string? key)
        (> (string-length key) 0)
        (let ((c0 (string-ref key 0)))
          (or (char-alphabetic? c0) (char=? c0 #\_))
        ) ;let
        (let loop
          ((i 1))
          (or (= i (string-length key))
            (and (var-char? (string-ref key i)) (loop (+ i 1)))
          ) ;or
        ) ;let
      ) ;and
    ) ;define

    (define (sh-var-set! key val)
      (unless (valid-var-name? key)
        (error 'value-error
          "gfsh: 非法变量名（需匹配 [A-Za-z_][A-Za-z0-9_]*）"
          key
        ) ;error
      ) ;unless
      (unless (string? val)
        (error 'value-error "gfsh: 变量值必须是字符串" val)
      ) ;unless
      (putenv key val)
      (let ((existing (assoc key *sh-variables*)))
        (if existing
          (set-cdr! existing val)
          (set! *sh-variables* (cons (cons key val) *sh-variables*))
        ) ;if
      ) ;let
    ) ;define

    (define (sh-var-ref key)
      (unless (string? key)
        (error 'value-error "gfsh: 变量名必须是字符串" key)
      ) ;unless
      (let ((local (assoc key *sh-variables*)))
        (if local
          (cdr local)
          (let ((value (getenv key)))
            (if value
              value
              (error 'value-error (string-append "gfsh: " key ": unbound variable") key)
            ) ;if
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    ;; 波浪号展开：~ 在执行阶段按平台取 home 变量，
    ;; 解析阶段只标记为 (sh-tilde) 节点（与 sh-ref 同属展开语义，
    ;; 平台判断集中在执行层，保持 AST 平台无关）。
    ;; Windows 取 USERPROFILE，其它取 HOME；未设置/为空时报可读错误
    ;; （与 sh-ref 的 unbound variable、eval-cd 的 HOME 未设置一致）。
    (define (expand-tilde)
      (let* ((var (if (os-windows?) "USERPROFILE" "HOME")) (home (getenv var)))
        (if (and home (not (string=? home "")))
          home
          (error 'value-error (string-append "gfsh: ~: " var " 环境变量未设置"))
        ) ;if
      ) ;let*
    ) ;define

    (define (sh-expand-arg arg eval-cmd-proc)
      (cond ((string? arg) arg)
            ((pair? arg)
             (let ((op (car arg)) (args (cdr arg)))
               (case op
                ((sh-ref) (sh-var-ref (car args)))
                ((sh-tilde) (expand-tilde))
                ((sh-concat)
                 (apply string-append (map (lambda (x) (sh-expand-arg x eval-cmd-proc)) args))
                ) ;
                ((sh-cmd) (eval-cmd-proc (car args)))
                (else (error "unknown arg expansion node" arg))
               ) ;case
             ) ;let
            ) ;
            (else (error "invalid argument to expand" arg))
      ) ;cond
    ) ;define

    (define (prohibited-rm-error!)
      (error 'security-error
        "gfsh security error: 'rm' command is strictly prohibited for safety. Please use 'trash' instead (e.g. run 'scoop install trash' on Windows)."
      ) ;error
    ) ;define

    ;; 命令名规范化后再匹配黑名单：去路径前缀、折叠大小写、
    ;; 去 Windows 可执行后缀（rm.exe 与 rm 等价，PATHEXT 使两者都能执行）。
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

    (define (rm-command-name? head)
      (cond ((symbol? head) (rm-command-name? (symbol->string head)))
            ((string? head) (string=? (canonical-command-name head) "rm"))
            (else #f)
      ) ;cond
    ) ;define

    (define (sh-check-safety! ast)
      (cond ((not (pair? ast)) #t)
            ((rm-command-name? (car ast)) (prohibited-rm-error!))
            (else
              (for-each (lambda (sub) (when (pair? sub) (sh-check-safety! sub))) (cdr ast))
              #t
            ) ;else
      ) ;cond
    ) ;define

    ;; 判定 MSYS/Git Bash 风格盘符映射路径：/c/... 或 /c
    ;; （/ + 单字母 + 可选 /与后续路径）。仅做结构判定，不含平台判断——
    ;; 平台判断由调用方负责，保持函数纯粹便于测试。
    (define (msys-drive-path? target)
      (and (string? target)
        (>= (string-length target) 2)
        (char=? (string-ref target 0) #\/)
        (char-alphabetic? (string-ref target 1))
        (or (= (string-length target) 2) (char=? (string-ref target 2) #\/))
      ) ;and
    ) ;define

    ;; Windows 上以 / 开头的路径均为 MSYS/POSIX 风格：/c/... 是盘符映射
    ;; （chdir 不识别），/tmp/ /usr/... 是虚拟挂载点（无对应 Windows 实体）。
    ;; 两者交给 Windows API 都会出错或误落到 cwd 下相对路径，故一律拦截。
    ;; /dev/null 等空设备由重定向层单独映射，不在此处判断。
    (define (sh-msys-drive-path? target)
      (and (os-windows?)
        (string? target)
        (> (string-length target) 0)
        (char=? (string-ref target 0) #\/)
      ) ;and
    ) ;define

    ;; 常见 MSYS 虚拟挂载点 → 等价 Windows 环境变量。gfsh 不解析挂载表
    ;; （MSYS/FSTAB 路径跨机器不可移植），只对最常见的临时目录给出
    ;; 等价语义建议。其余挂载点（/usr 等）无通用映射，提示使用真实路径。
    (define (msys-mount-suggest target)
      (let ((lower (string-downcase target)))
        (cond
          ;; /tmp 或 /tmp/... → $TMP（Windows 上等价于 %TEMP%）
          ((or (string=? lower "/tmp") (string-starts? lower "/tmp/"))
           (string-append "$TMP" (substring target 4 (string-length target)))
          ) ;
          ;; 其他挂载点（/usr /etc /var 等）无通用 Windows 映射
          (else #f)
        ) ;cond
      ) ;let
    ) ;define

    ;; 针对 MSYS 风格路径给出可读的 Windows 风格建议：
    ;; /c/Users/x → C:/Users/x，/c → C:/，/tmp/x → $TMP/x，
    ;; 其余 / 开头路径 → 提示使用真实 Windows 路径。
    (define (sh-msys-suggest target)
      (cond
       ((msys-drive-path? target)
        (string-append (string (char-upcase (string-ref target 1)) #\:)
          (if (> (string-length target) 2)
            (substring target 2 (string-length target))
            "/"
          ) ;if
        ) ;string-append
       ) ;
       ((msys-mount-suggest target))
       (else "no equivalent Windows path; please use a real Windows path")
      ) ;cond
    ) ;define

  ) ;begin
) ;define-library
