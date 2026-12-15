;; openai-parse-tool-arguments
;; 解析完整的工具参数，区分空输入和损坏的 JSON。
;;
;; 语法
;; ----
;; (openai-parse-tool-arguments raw)
;;
;; 参数
;; ----
;; raw : 完整的参数字符串或已经解析的对象。
;;
;; 返回值
;; ----
;; 空输入返回 JSON 空对象，合法参数保留原值，解析失败沿用空列表回退。
(import (liii check) (liii pi ai api openai-tool-arguments))
(check-set-mode! 'report-failed)
(check (openai-parse-tool-arguments "") => '(()))
(check (openai-parse-tool-arguments " \n\t") => '(()))
(check (openai-parse-tool-arguments "{") => '())
(check (openai-parse-tool-arguments '(("s" . ""))) => '(("s" . "")))
(check (openai-parse-tool-arguments "{\"s\":\"\"}") => '(("s" . "")))

(check-report)
