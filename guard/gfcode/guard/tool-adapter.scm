;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode guard tool-adapter)
  (import (scheme base)
    (liii gfsh parser)
    (liii string)
    (liii gfsh state)
    (gfcode guard ast)
    (gfcode guard config)
    (gfcode guard policy)
    (gfcode guard workspace)
    (gfcode guard readonly)
    (gfcode guard types)
  ) ;import
  (export sh-guard-check-bash sh-guard-check-tool-call
    sh-guard-check-tool-call-with-policy sh-guard-decision-reason
  ) ;export
  (begin

    (define (error-message key args)
      (if (and (pair? args) (string? (car args)))
        (car args)
        (object->string (cons key args))
      ) ;if
    ) ;define

    (define (sh-guard-decision-reason decision)
      (let loop
        ((rest (sh-guard-decision-violations decision)))
        (cond ((null? rest) "Tool execution blocked by Guard")
              ((and (eq? (sh-guard-decision-effect decision) 'block)
                 (eq? (sh-guard-violation-effect (car rest)) 'block)
               ) ;and
               (sh-guard-violation-reason (car rest))
              ) ;
              (else (loop (cdr rest)))
        ) ;cond
      ) ;let
    ) ;define

    (define (decision->event decision)
      (if (eq? (sh-guard-decision-effect decision) 'block)
        (list 'block (sh-guard-decision-reason decision))
        'continue
      ) ;if
    ) ;define

    (define (analysis-block command key args)
      (make-sh-guard-block (string-append "Guard analysis failed closed: " (error-message key args))
        "analysis.error"
      ) ;make-sh-guard-block
    ) ;define

    ;; 只读模式下 bash 命令的写意图文案。决策类型与既有的 block 一致，
    ;; 通过 make-sh-guard-block 统一返回，沿用 decision->event 转 'block 事件。
    (define (read-only-block)
      (make-sh-guard-block
        "bash: read-only mode forbids file/directory changes"
        "block.read-only"
      ) ;make-sh-guard-block
    ) ;define

    (define (sh-guard-check-bash command cwd policy)
      (cond ((not (string? command))
             (make-sh-guard-block "Guard requires bash input.command to be a string"
               "input.error"
             ) ;make-sh-guard-block
            ) ;
            ((sh-guard-policy-config-error policy)
             (make-sh-guard-block (sh-guard-policy-config-error policy) "config.error")
            ) ;
            (else
              (catch #t
                (lambda ()
                  (let ((ast (bash->sh-stem command)))
                    ;; 只读模式优先于策略匹配：先看 AST 是否含写意图，命中即
                    ;; 拦截；否则交策略匹配。解析/分析异常仍由下方 catch 兜底。
                    (if (eq? (sh-guard-read-only-decision ast) 'block)
                      (read-only-block)
                      (sh-guard-check-ast ast cwd policy)
                    ) ;if
                  ) ;let
                ) ;lambda
                (lambda (key . args) (analysis-block command key args))
              ) ;catch
            ) ;else
      ) ;cond
    ) ;define

    (define (input-command input)
      (and (list? input)
        (let ((entry (or (assq 'command input) (assoc "command" input))))
          (and entry (cdr entry))
        ) ;let
      ) ;and
    ) ;define

    (define (payload-field payload key)
      (let ((entry (or (assq key payload) (assoc key payload))))
        (and entry (cdr entry))
      ) ;let
    ) ;define

    (define (input-path input)
      (and (list? input)
        (let ((entry (or (assoc "path" input) (assq 'path input))))
          (and entry (cdr entry))
        ) ;let
      ) ;and
    ) ;define

    ;; edit / write 工具：把 path 合成 invocation 交给同一套策略匹配，
    ;; 写目标恒为入参 path。
    (define (file-tool-invocation tool raw-path)
      (list (cons 'tool tool)
        (cons 'command tool)
        (cons 'args (list raw-path))
        (cons 'dynamic-command? #f)
        (cons 'dynamic-args? #f)
        (cons 'write-target raw-path)
      ) ;list
    ) ;define

    ;; 路径形态预检：Windows 上 MSYS/POSIX 风格路径（/c/... /tmp/...）会被
    ;; 底层 path-resolve 当相对路径误解析，落点既不命中真实文件也不在工作区内，
    ;; 笼统报"禁止向工作区之外的文件写入"反而掩盖了真正成因。复用 gfsh 的检测
    ;; 与文案，在策略匹配之前拦截，向 agent 返回可读的 Windows 风格建议。
    ;; 非 Windows / 非 MSYS 路径放行。read / edit / write 三个带 path 的文件
    ;; 工具统一在此守卫，避免各工具各自重复实现。guard 返回给 agent 的文案
    ;; 不带 gfsh 前缀（与 gfsh 内建/重定向的文案区分），故本地裁掉统一文案的
    ;; "gfsh: " 前缀，仅保留 "<tool>: MSYS-style ..." 形态。
    (define (sh-guard-msys-message tool raw-path)
      (let* ((full (sh-msys-error-message tool raw-path))
             (prefix "gfsh: ")
             (n (string-length prefix))
            ) ;
        ;; sh-msys-error-message 固定以 "gfsh: " 开头，guard 调用点裁掉它。
        (if (and (>= (string-length full) n) (string=? (substring full 0 n) prefix))
          (substring full n (string-length full))
          full
        ) ;if
      ) ;let*
    ) ;define

    (define (sh-guard-block-msys-path tool raw-path)
      (make-sh-guard-block (sh-guard-msys-message tool raw-path) "block.msys-path")
    ) ;define

    ;; 命中 MSYS 路径则返回 block 决策，否则 #f。path 缺失或非 MSYS 一律不命中，
    ;; 把"无 path"的 fail-closed 留给 sh-guard-check-file-tool 按工具语义处理。
    (define (sh-guard-msys-block tool input)
      (let ((raw-path (input-path input)))
        (and (string? raw-path)
          (sh-msys-drive-path? raw-path)
          (sh-guard-block-msys-path tool raw-path)
        ) ;and
      ) ;let
    ) ;define

    ;; 拿不到 path 就无法判断是否越出工作区，按 fail-closed 处理。
    (define (sh-guard-check-file-tool tool input cwd policy)
      (cond ((sh-guard-policy-config-error policy)
             (make-sh-guard-block (sh-guard-policy-config-error policy) "config.error")
            ) ;
            ((not (string? (input-path input)))
             (make-sh-guard-block (string-append "Guard requires " tool " input.path to be a string")
               "input.error"
             ) ;make-sh-guard-block
            ) ;
            (else
              (sh-guard-decide-invocations (list (file-tool-invocation tool (input-path input)))
                policy
                cwd
              ) ;sh-guard-decide-invocations
            ) ;else
      ) ;cond
    ) ;define

    (define (check-payload payload cwd policy)
      (let ((tool (payload-field payload 'tool)) (input (payload-field payload 'input)))
        (cond
         ((equal? tool "bash")
          (decision->event (sh-guard-check-bash (input-command input) cwd policy))
         ) ;
         ((member tool '("read" "edit" "write"))
          ;; MSYS 路径形态预检先于策略匹配，统一覆盖 read/edit/write，
          ;; 避免笼统的 outside-workspace 报错掩盖真正成因。非 MSYS 路径
          ;; 按 tool 分流：edit/write 交策略匹配，read 未受管放行。
          (let ((msys (sh-guard-msys-block tool input)))
            (if msys
              (decision->event msys)
              (if (member tool '("edit" "write"))
                (decision->event (sh-guard-check-file-tool tool input cwd policy))
                'continue
              ) ;if
            ) ;if
          ) ;let
         ) ;
         (else 'continue)
        ) ;cond
      ) ;let
    ) ;define

    ;; 显式 policy 版本：供临时叠加层在每次工具调用时换用策略快照。
    ;; 可选 extra-workspaces：额外工作区目录（add-dir）绝对路径列表，
    ;; 在判定期间绑定到 guard 动态参数，使 outside-workspace 规则把这些目录
    ;; 也视为"工作区内"。
    (define* (sh-guard-check-tool-call-with-policy cwd policy (extra-workspaces '()))
      (lambda (payload)
        (catch #t
          (lambda ()
            (sh-guard-with-extra-workspaces extra-workspaces
              (lambda () (check-payload payload cwd policy))
            ) ;sh-guard-with-extra-workspaces
          ) ;lambda
          (lambda (key . args)
            (list 'block
              (string-append "Guard internal error; execution blocked: "
                (error-message key args)
              ) ;string-append
            ) ;list
          ) ;lambda
        ) ;catch
      ) ;lambda
    ) ;define*

    (define (sh-guard-check-tool-call cwd . opt-paths)
      (sh-guard-check-tool-call-with-policy cwd
        (apply sh-guard-load-policy cwd opt-paths)
      ) ;sh-guard-check-tool-call-with-policy
    ) ;define

  ) ;begin
) ;define-library
