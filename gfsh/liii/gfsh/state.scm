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
  (export sh-var-set! sh-var-ref sh-expand-arg sh-check-safety!)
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

  ) ;begin
) ;define-library
