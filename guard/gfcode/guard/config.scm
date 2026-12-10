;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode guard config)
  (import (scheme base)
    (liii error)
    (liii json)
    (liii list)
    (liii path)
    (liii string)
    (liii pi code core tools read)
    (liii sys)
    (gfcode guard types)
  ) ;import
  (export sh-guard-load-policy sh-guard-parse-policy sh-guard-merge-policies
    sh-guard-default-policy-path sh-guard-user-policy-path
    sh-guard-project-policy-path sh-guard-rules-dir sh-guard-load-rule-by-id
  ) ;export
  (begin

    (define %guard-source-file (library-file))

    (define (config-error message)
      (error 'sh-guard-config-error message)
    ) ;define

    (define (field object key)
      (let ((entry (assoc key object)))
        (if entry (cdr entry) '())
      ) ;let
    ) ;define

    (define (required-string object key rule-id)
      (let ((value (field object key)))
        (if (and (string? value) (not (string-null? value)))
          value
          (config-error (string-append "rule " rule-id " requires non-empty string " key))
        ) ;if
      ) ;let
    ) ;define

    ;; 可选非空字符串字段：字段缺省返回 #f（表示“不限制”），显式存在但不是
    ;; 非空字符串则报配置错误，避免把写错的字段静默当成缺省。
    (define (optional-string object key rule-id)
      (let ((value (field object key)))
        (cond ((null? value) #f)
              ((and (string? value) (not (string-null? value))) value)
              (else (config-error (string-append "rule " rule-id " field " key " must be a non-empty string")
                    ) ;config-error
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

    ;; 可选布尔字段：(liii json) 把 JSON 布尔解析成符号 true / false，这里统一成
    ;; Scheme 布尔值。
    (define (optional-boolean object key rule-id)
      (let ((value (field object key)))
        (cond ((null? value) #f)
              ((eq? value 'true) #t)
              ((eq? value 'false) #f)
              ((boolean? value) value)
              (else (config-error (string-append "rule " rule-id " field " key " must be a boolean")
                    ) ;config-error
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define (optional-string-list object key rule-id)
      (let ((value (field object key)))
        (cond ((null? value) '())
              ((not (vector? value))
               (config-error (string-append "rule " rule-id " field " key " must be an array"))
              ) ;
              (else
                (map
                  (lambda (item)
                    (if (string? item)
                      item
                      (config-error (string-append "rule " rule-id " field " key " must contain strings")
                      ) ;config-error
                    ) ;if
                  ) ;lambda
                  (vector->list value)
                ) ;map
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define (json->rule object)
      (unless (json-object? object)
        (config-error "each rule must be a JSON object")
      ) ;unless
      (let* ((id (required-string object "id" "<unknown>"))
             (raw-effect (required-string object "effect" id))
             (effect
               (cond ((string=? raw-effect "allow") 'allow)
                     ((string=? raw-effect "block") 'block)
                     (else (config-error (string-append "rule " id " has invalid effect")))
               ) ;cond
             ) ;effect
             (raw-priority (field object "priority"))
             (priority (if (null? raw-priority) 0 raw-priority))
             ;; command 缺省表示“任意命令”，tool 缺省为 bash
             (command (optional-string object "command" id))
             (raw-tool (optional-string object "tool" id))
             (tool (if raw-tool raw-tool "bash"))
             (path-prefix (optional-string object "pathPrefix" id))
             (path-prefix-negate (optional-boolean object "pathPrefixNegate" id))
             (args-value (field object "args"))
             (args (if (null? args-value) #f (optional-string-list object "args" id)))
             (subcommand-value (field object "subcommand"))
             (subcommand (if (null? subcommand-value) #f (required-string object "subcommand" id))
             ) ;subcommand
             (required-options (optional-string-list object "requiredOptions" id))
             (forbidden-options (optional-string-list object "forbiddenOptions" id))
             (raw-dynamic (field object "dynamicArgs"))
             (dynamic-args (if (null? raw-dynamic) (if (eq? effect 'block) "block" "allow") raw-dynamic)
             ) ;dynamic-args
             (raw-reason (field object "reason"))
             (reason (if (null? raw-reason) (string-append "Guard rule " id " matched") raw-reason)
             ) ;reason
            ) ;
        (unless (integer? priority)
          (config-error (string-append "rule " id " priority must be an integer"))
        ) ;unless
        (unless (member dynamic-args '("allow" "block"))
          (config-error (string-append "rule " id " dynamicArgs must be allow or block"))
        ) ;unless
        (unless (string? reason)
          (config-error (string-append "rule " id " reason must be a string"))
        ) ;unless
        (when (and path-prefix-negate (not path-prefix))
          (config-error (string-append "rule " id " pathPrefixNegate requires pathPrefix")
          ) ;config-error
        ) ;when
        (make-sh-guard-rule id effect priority command args subcommand
          required-options forbidden-options dynamic-args reason tool
          path-prefix path-prefix-negate
        ) ;make-sh-guard-rule
      ) ;let*
    ) ;define

    (define (ensure-unique-ids rules)
      (let loop
        ((rest rules) (seen '()))
        (cond ((null? rest) rules)
              ((member (sh-guard-rule-id (car rest)) seen)
               (config-error (string-append "duplicate rule id " (sh-guard-rule-id (car rest)))
               ) ;config-error
              ) ;
              (else
                (loop (cdr rest) (cons (sh-guard-rule-id (car rest)) seen))
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define (flatten-rule-set raw-rule-sets set-name)
      (let ((set-def (assoc set-name raw-rule-sets)))
        (if (not set-def)
          (config-error (string-append "Guard policy enabledRuleSets references unknown set: " set-name)
          ) ;config-error
          (let ((set-object (cdr set-def)))
            (unless (json-object? set-object)
              (config-error (string-append "Guard policy ruleSet " set-name " must be an object")
              ) ;config-error
            ) ;unless
            (let ((raw-rules (field set-object "rules")))
              (unless (vector? raw-rules)
                (config-error (string-append "Guard policy ruleSet " set-name " requires a rules array")
                ) ;config-error
              ) ;unless
              (map
                (lambda (item)
                  (cond ((json-object? item) (json->rule item))
                        ((string? item) (sh-guard-load-rule-by-id item))
                        (else (config-error (string-append "ruleSet " set-name " rule must be object or rule-id string")
                              ) ;config-error
                        ) ;else
                  ) ;cond
                ) ;lambda
                (vector->list raw-rules)
              ) ;map
            ) ;let
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    ;; rule-id 字符串引用：到内置规则库 resources/rules/<id>.json 读文件加载。
    ;; 规则库全局共享、不参与三层合并，policy 通过 rule-id 引用。文件不存在或
    ;; 解析失败抛 sh-guard-config-error，沿调用链被 load-layer 的 catch 捕获
    ;; 成 fail-closed 的配置错误 policy。
    (define (sh-guard-rules-dir)
      (let* ((source-dir (path-parent (path %guard-source-file)))
             (guard-root (path-parent (path-parent source-dir)))
            ) ;
        (path->string (path-join guard-root "resources" "rules"))
      ) ;let*
    ) ;define

    (define (sh-guard-load-rule-by-id rule-id)
      (let ((rule-path (path-join (path (sh-guard-rules-dir)) (string-append rule-id ".json"))
            ) ;rule-path
           ) ;
        (if (not (path-exists? rule-path))
          (config-error (string-append "Guard rule-id reference not found: " rule-id))
          (json->rule (string->json (path-read-text rule-path)))
        ) ;if
      ) ;let
    ) ;define

    (define (parse-rule-sets raw-rule-sets json)
      (unless (json-object? raw-rule-sets)
        (config-error "Guard policy ruleSets must be an object")
      ) ;unless
      (let* ((raw-enabled (field json "enabledRuleSets"))
             (enabled-names (if (vector? raw-enabled) (vector->list raw-enabled) '()))
            ) ;
        (for-each (lambda (name)
                    (unless (string? name)
                      (config-error "Guard policy enabledRuleSets must contain strings")
                    ) ;unless
                  ) ;lambda
          enabled-names
        ) ;for-each
        (let ((rules (append-map (lambda (set-name) (flatten-rule-set raw-rule-sets set-name))
                       enabled-names
                     ) ;append-map
              ) ;rules
             ) ;
          (make-sh-guard-policy (ensure-unique-ids rules) #f)
        ) ;let
      ) ;let*
    ) ;define

    (define (sh-guard-parse-policy json)
      (unless (json-object? json)
        (config-error "Guard policy must be a JSON object")
      ) ;unless
      (let ((raw-rule-sets (field json "ruleSets")))
        (cond ((not (null? raw-rule-sets)) (parse-rule-sets raw-rule-sets json))
              (else
                (let ((raw-rules (field json "rules")))
                  (unless (vector? raw-rules)
                    (config-error "Guard policy requires a rules array or ruleSets")
                  ) ;unless
                  (make-sh-guard-policy (ensure-unique-ids (map json->rule (vector->list raw-rules)))
                    #f
                  ) ;make-sh-guard-policy
                ) ;let
              ) ;else
        ) ;cond
      ) ;let
    ) ;define

    (define (merge-rules base-rules override-rules)
      (let loop
        ((rest override-rules) (result base-rules))
        (if (null? rest)
          result
          (let ((rule (car rest)))
            (loop (cdr rest)
              (append
                (remove (lambda (old) (string=? (sh-guard-rule-id old) (sh-guard-rule-id rule)))
                  result
                ) ;remove
                (list rule)
              ) ;append
            ) ;loop
          ) ;let
        ) ;if
      ) ;let
    ) ;define

    (define (sh-guard-merge-policies base override)
      (make-sh-guard-policy (merge-rules (sh-guard-policy-rules base) (sh-guard-policy-rules override))
        (or (sh-guard-policy-config-error base) (sh-guard-policy-config-error override))
      ) ;make-sh-guard-policy
    ) ;define

    ;; 配置损坏时的 fail-closed 兜底：config-error 字段优先于所有普通规则，
    ;; 受管 bash 调用一律 block。rules 为空，仅承载错误信息。
    (define (fallback-policy message)
      (make-sh-guard-policy '() message)
    ) ;define

    (define (error-message key args)
      (if (and (pair? args) (string? (car args)))
        (car args)
        (object->string (cons key args))
      ) ;if
    ) ;define

    (define (load-layer file)
      (if (not (path-exists? (path file)))
        (make-sh-guard-policy '() #f)
        (catch #t
          (lambda () (sh-guard-parse-policy (string->json (path-read-text (path file)))))
          (lambda (key . args)
            (fallback-policy (string-append "Guard configuration error in "
                               (path->string (path file))
                               ": "
                               (error-message key args)
                             ) ;string-append
            ) ;fallback-policy
          ) ;lambda
        ) ;catch
      ) ;if
    ) ;define

    (define (sh-guard-default-policy-path)
      (let* ((source-dir (path-parent (path %guard-source-file)))
             (guard-root (path-parent (path-parent source-dir)))
            ) ;
        (path->string (path-resolve (path-join guard-root "resources" "default-policy.json"))
        ) ;path->string
      ) ;let*
    ) ;define

    (define (sh-guard-user-policy-path)
      (path->string (path-join (gf-get-config-dir) "guard.json"))
    ) ;define

    (define (sh-guard-project-policy-path cwd)
      (path->string (path-join (path cwd) ".gf" "agent" "guard.json"))
    ) ;define

    (define (sh-guard-load-policy cwd . opt-paths)
      (let* ((builtin-path (if (pair? opt-paths) (car opt-paths) (sh-guard-default-policy-path))
             ) ;builtin-path
             (user-path (if (>= (length opt-paths) 2) (cadr opt-paths) (sh-guard-user-policy-path))
             ) ;user-path
             (project-path (if (>= (length opt-paths) 3)
                             (caddr opt-paths)
                             (sh-guard-project-policy-path cwd)
                           ) ;if
             ) ;project-path
             (builtin (load-layer builtin-path))
             (user (load-layer user-path))
             (project (load-layer project-path))
            ) ;
        (cond ((sh-guard-policy-config-error builtin) builtin)
              ((sh-guard-policy-config-error user) user)
              ((sh-guard-policy-config-error project) project)
              (else (sh-guard-merge-policies (sh-guard-merge-policies builtin user) project))
        ) ;cond
      ) ;let*
    ) ;define

  ) ;begin
) ;define-library
