;; pi-agent-assoc-val
;; 在 alist 中安全按主键或备选键查询对应的值，并在未命中时返回默认值。
;;
;; 语法
;; ----
;; (pi-agent-assoc-val key alt-key obj default-val)
;;
;; 参数
;; ----
;; key : any?，主键名（如符号 'content）。
;; alt-key : any?，备选键名（如字符串 "content"）。
;; obj : any?，待查询的 alist 对象；非 alist（字符串 / #f / vector /
;;       非 alist 的 pair 如 (1 2)、("a" "b")、点对）时不抛异常。
;; default-val : any?，未找到键时的兜底默认值。
;;
;; 返回值
;; ----
;; any?，匹配项的 cdr 值；若未匹配或 obj 非 alist 则返回 default-val。

(import (scheme base) (liii check) (liii pi agent tools-shared))

(check-set-mode! 'report-failed)

;; 1. 命中主键（symbol）
(let ((alist '((type . "text") ("type" . "alt-text"))))
  (check (pi-agent-assoc-val 'type "type" alist "") => "text")
) ;let

;; 2. 命中备选键（string）
(let ((alist '(("type" . "toolCall"))))
  (check (pi-agent-assoc-val 'type "type" alist "") => "toolCall")
) ;let

;; 3. 两个键均未命中：返回兜底默认值
(let ((alist '((other . 123))))
  (check (pi-agent-assoc-val 'type "type" alist "default") => "default")
) ;let

;; 4. 非 pair 或空 alist：返回兜底默认值
(check (pi-agent-assoc-val 'type "type" '() #f) => #f)

;; 5. 非 list 形状（#259：执行器可能返回任意值）：不抛 type-error，
;;    直接返回兜底默认值
(check (pi-agent-assoc-val 'isError "isError" "foo" #f) => #f)
(check (pi-agent-assoc-val 'isError "isError" #f 'fallback) => 'fallback)
(check (pi-agent-assoc-val 'isError "isError" #(1 2) #f) => #f)
(check (pi-agent-assoc-val 'isError "isError" 42 #f) => #f)

;; 6. 非 alist 的 pair（s7 的 assoc 会抛 type-error）：同样返回兜底默认值
(check (pi-agent-assoc-val 'isError "isError" '(1 2) #f) => #f)
(check (pi-agent-assoc-val 'isError "isError" '("a" "b") 'fallback)
  =>
  'fallback
) ;check
(check (pi-agent-assoc-val 'isError "isError" (cons "a" "b") #f) => #f)
(check (pi-agent-assoc-val 'isError "isError" '((type . "text") 5) #f) => #f)

(check-report)
