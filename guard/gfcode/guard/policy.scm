;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode guard policy)
  (import (scheme base)
    (scheme char)
    (liii list)
    (liii os)
    (liii path)
    (liii path stat)
    (liii string)
    (srfi srfi-13)
    (gfcode guard types)
  ) ;import
  (export sh-guard-canonical-command
    sh-guard-match-invocations
    sh-guard-decide-invocations
  ) ;export
  (begin

    (define (last-index text char)
      (let loop
        ((index (- (string-length text) 1)))
        (cond ((< index 0) -1)
              ((char=? (string-ref text index) char) index)
              (else (loop (- index 1)))
        ) ;cond
      ) ;let
    ) ;define

    (define (sh-guard-canonical-command name)
      (let* ((text (if (symbol? name) (symbol->string name) name))
             (separator (max (last-index text #\\) (last-index text #\/)))
             (base (if (>= separator 0) (substring text (+ separator 1)) text))
             (lower (string-downcase base))
             (dot (last-index lower #\.))
            ) ;
        (if
          (and (> dot 0) (member (substring lower (+ dot 1)) '("exe" "cmd" "bat"
                                                               "com")))
          (substring lower 0 dot)
          lower
        ) ;if
      ) ;let*
    ) ;define

    (define (invocation-field invocation key)
      (let ((entry (assq key invocation)))
        (if entry (cdr entry) #f)
      ) ;let
    ) ;define

    ;; invocation 未标注 tool 时按 bash 处理，兼容 walker 之外的旧调用方。
    (define (invocation-tool invocation)
      (let ((tool (invocation-field invocation 'tool)))
        (if (string? tool) tool "bash")
      ) ;let
    ) ;define

    (define (display-command invocation)
      (string-append
        (let ((command (invocation-field invocation 'command)))
          (if (string? command) command "<unknown>")
        ) ;let
        (let loop
          ((args (invocation-field invocation 'args)) (result ""))
          (if (not (pair? args))
            result
            (loop (cdr args)
              (string-append result " " (if (string? (car args)) (car args) "<dynamic>"))
            ) ;loop
          ) ;if
        ) ;let
      ) ;string-append
    ) ;define

    (define (option-present? actual expected)
      (let ((prefix (string-append expected "=")))
        (or (string=? actual expected) (string-prefix? prefix actual))
      ) ;let
    ) ;define

    (define (has-option? args option)
      (let loop
        ((rest args))
        (cond ((not (pair? rest)) #f)
              ((not (string? (car rest))) #f)
              ((string=? (car rest) "--") #f)
              ((option-present? (car rest) option) #t)
              ((and (string-prefix? "-" (car rest))
                 (not (string-prefix? "--" (car rest)))
                 (> (string-length option) 2)
                 (string-prefix? "-" option)
                 (not (string-prefix? "--" option))
               ) ;and
               (string-contains? (substring (car rest) 1) (substring option 1))
              ) ;
              (else (loop (cdr rest)))
        ) ;cond
      ) ;let
    ) ;define

    (define (static-args-equal? actual expected)
      (cond ((null? expected) (null? actual))
            ((not (pair? actual)) #f)
            ((not (string? (car actual))) #f)
            ((string=? (car actual) (car expected))
             (static-args-equal? (cdr actual) (cdr expected))
            ) ;
            (else #f)
      ) ;cond
    ) ;define

    (define (matches-args? rule invocation)
      (let ((expected (sh-guard-rule-args rule))
            (actual (invocation-field invocation 'args))
           ) ;
        (if expected (static-args-equal? actual expected) #t)
      ) ;let
    ) ;define

    (define (matches-subcommand? rule invocation)
      (let ((expected (sh-guard-rule-subcommand rule))
            (args (invocation-field invocation 'args))
           ) ;
        (if expected
          (let loop
            ((rest args))
            (cond ((not (pair? rest)) #f)
                  ((not (string? (car rest))) #f)
                  ((string=? (car rest) expected) #t)
                  ((string-prefix? "-" (car rest)) (loop (cdr rest)))
                  (else #f)
            ) ;cond
          ) ;let
          #t
        ) ;if
      ) ;let
    ) ;define

    ;; command 缺省或取 '*' 表示“任意命令”。
    (define (any-command? command)
      (or (not (string? command)) (string=? command "*"))
    ) ;define

    (define (matches-tool? rule invocation)
      (let ((expected (sh-guard-rule-tool rule)))
        (or (not (string? expected)) (string=? expected (invocation-tool invocation)))
      ) ;let
    ) ;define

    (define (matches-command? rule invocation)
      (let ((expected (sh-guard-rule-command rule))
            (actual (invocation-field invocation 'command))
           ) ;
        (or (any-command? expected)
          (and (string? actual)
            (string=? (sh-guard-canonical-command actual)
              (sh-guard-canonical-command expected)
            ) ;string=?
          ) ;and
        ) ;or
      ) ;let
    ) ;define

    ;; @tmpdir 特殊前缀：规则 pathPrefix 以整段 token "@tmpdir" 开头时，展开为当前
    ;; 平台的临时目录。取值顺序 TMPDIR > TEMP > TMP，都缺省时回退 "/tmp"。
    ;; 只展开规则侧路径：invocation 的写目标保持原样，避免与工具自身的路径解析
    ;; 语义分叉（工具不认 @tmpdir，展开后反而会放行到别处）。
    (define %tmpdir-token "@tmpdir")

    (define (tmpdir-root)
      (let loop
        ((names '("TMPDIR" "TEMP" "TMP")))
        (cond ((null? names) "/tmp")
              (else
                (let ((value (getenv (car names))))
                  (if (and (string? value) (not (string-null? value))) value (loop (cdr names)))
                ) ;let
              ) ;else
        ) ;cond
      ) ;let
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
    (define (prefix-path raw cwd)
      (let ((expanded (expand-tmpdir raw)))
        (or (physical-path expanded cwd) (resolve-against expanded cwd))
      ) ;let
    ) ;define

    ;; 物理解析要调 path-stat，缺失路径会抛 file-not-found-error。Goldfish Scheme
    ;; 在 filter / any / every 的谓词里捕获异常会静默终止进程（无报错、退出码 0），
    ;; 而规则匹配恰恰跑在 filter 谓词里：写目标还不存在（write 新建文件的常态）
    ;; 就会让整个进程消失。因此前缀与写目标必须在进入 filter 之前解析好：每条规则、
    ;; 每条 invocation 各解析一次，谓词内只做纯路径比较。
    (define %no-target 'no-write-target)

    (define (prepare-rule rule cwd)
      (let ((prefix (sh-guard-rule-path-prefix rule)))
        (cons rule (if (string? prefix) (prefix-path prefix cwd) #f))
      ) ;let
    ) ;define

    (define (prepare-invocation invocation cwd)
      (let ((target (invocation-field invocation 'write-target)))
        (cons invocation (if (string? target) (physical-path target cwd) %no-target))
      ) ;let
    ) ;define

    ;; 预处理本身同样用显式循环，不走高阶函数。
    (define (prepare-all prepare items cwd)
      (let loop
        ((rest items) (acc '()))
        (if (null? rest)
          (reverse acc)
          (loop (cdr rest) (cons (prepare (car rest) cwd) acc))
        ) ;if
      ) ;let
    ) ;define

    ;; prefix / target 已在 filter 之外解析好。invocation 没有写目标时不命中。
    ;; 写目标无法物理解析时 fail-closed：带 pathPrefix 的 block 规则一律命中，
    ;; allow 规则一律不命中。
    (define (matches-path? rule prefix target)
      (cond ((not prefix) #t)
            ((eq? target %no-target) #f)
            ((not target) (eq? (sh-guard-rule-effect rule) 'block))
            (else
              (let ((within? (parts-prefix? (path-parts prefix) (path-parts target))))
                (if (sh-guard-rule-path-prefix-negate rule) (not within?) within?)
              ) ;let
            ) ;else
      ) ;cond
    ) ;define

    (define (dynamic-condition-matches? rule invocation)
      (and (invocation-field invocation 'dynamic-args?)
        (string=? (sh-guard-rule-dynamic-args rule) "block")
      ) ;and
    ) ;define

    (define (static-conditions-match? rule invocation)
      (and (matches-args? rule invocation)
        (matches-subcommand? rule invocation)
        (every (lambda (option) (has-option? (invocation-field invocation 'args) option))
          (sh-guard-rule-required-options rule)
        ) ;every
        (not
          (any (lambda (option) (has-option? (invocation-field invocation 'args) option))
            (sh-guard-rule-forbidden-options rule)
          ) ;any
        ) ;not
      ) ;and
    ) ;define

    (define (matches? rule invocation prefix target)
      (and (matches-tool? rule invocation)
        (matches-command? rule invocation)
        (matches-path? rule prefix target)
        (static-conditions-match? rule invocation)
        (or (not (invocation-field invocation 'dynamic-args?))
          (string=? (sh-guard-rule-dynamic-args rule) "block")
        ) ;or
      ) ;and
    ) ;define

    (define (dynamic-rule-matches? rule invocation prefix target)
      (and (matches-tool? rule invocation)
        (matches-command? rule invocation)
        (matches-path? rule prefix target)
        (invocation-field invocation 'dynamic-args?)
        (string=? (sh-guard-rule-dynamic-args rule) "block")
        (matches-subcommand? rule invocation)
        (every (lambda (option) (has-option? (invocation-field invocation 'args) option))
          (sh-guard-rule-required-options rule)
        ) ;every
        (not
          (any (lambda (option) (has-option? (invocation-field invocation 'args) option))
            (sh-guard-rule-forbidden-options rule)
          ) ;any
        ) ;not
      ) ;and
    ) ;define

    (define (rule->violation rule invocation)
      (make-sh-guard-violation (sh-guard-rule-id rule)
        (sh-guard-rule-effect rule)
        (sh-guard-rule-priority rule)
        (sh-guard-rule-reason rule)
        (display-command invocation)
        (invocation-field invocation 'dynamic-args?)
      ) ;make-sh-guard-violation
    ) ;define

    (define (optional-cwd opt-cwd)
      (if (pair? opt-cwd) (car opt-cwd) ".")
    ) ;define

    (define (sh-guard-match-invocations invocations policy . opt-cwd)
      (let* ((cwd (optional-cwd opt-cwd))
             (prepared-rules (prepare-all prepare-rule (sh-guard-policy-rules policy) cwd))
             (prepared-invocations (prepare-all prepare-invocation invocations cwd))
            ) ;
        (append-map
          (lambda (entry)
            (let ((invocation (car entry)) (target (cdr entry)))
              (map (lambda (rule-entry) (rule->violation (car rule-entry) invocation))
                (filter
                  (lambda (rule-entry)
                    (or (matches? (car rule-entry) invocation (cdr rule-entry) target)
                      (dynamic-rule-matches? (car rule-entry) invocation (cdr rule-entry) target)
                    ) ;or
                  ) ;lambda
                  prepared-rules
                ) ;filter
              ) ;map
            ) ;let
          ) ;lambda
          prepared-invocations
        ) ;append-map
      ) ;let*
    ) ;define

    (define (same-priority? priority violation)
      (= priority (sh-guard-violation-priority violation))
    ) ;define

    (define (sh-guard-decide-invocations invocations policy . opt-cwd)
      (let ((config-error (sh-guard-policy-config-error policy)))
        (if config-error
          (make-sh-guard-block config-error "config.error")
          (let ((violations (apply sh-guard-match-invocations invocations policy opt-cwd)))
            (if (null? violations)
              (make-sh-guard-allow)
              (let* ((priority (apply max (map sh-guard-violation-priority violations)))
                     (selected (filter (lambda (v) (same-priority? priority v)) violations))
                     (blocked
                       (filter (lambda (v) (eq? (sh-guard-violation-effect v) 'block)) selected)
                     ) ;blocked
                    ) ;
                (make-sh-guard-decision (if (pair? blocked) 'block 'allow)
                  (if (pair? blocked) 'forbidden 'none)
                  violations
                  #f
                ) ;make-sh-guard-decision
              ) ;let*
            ) ;if
          ) ;let
        ) ;if
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
