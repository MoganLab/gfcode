;; PI_ALL_TOOL_NAMES
;; 内置核心工具全量名单表。question 已剥离为独立 domain 扩展，不再在此名单。
;;
;; 语法
;; ----
;; (PI_ALL_TOOL_NAMES ...)
;;
;; 参数
;; ----
;; 见各断言场景：本测试按用例组织，覆盖典型入参。
;;
;; 返回值
;; ------
;; 见各断言场景：按被测函数实际返回值断言。

(import (scheme base) (liii check) (liii pi code core tools))

(check-set-mode! 'report-failed)

;; 工具名单表内容断言
(check (length PI_ALL_TOOL_NAMES) => 7)
(check-true (not (member "question" PI_ALL_TOOL_NAMES)))
(check (car PI_ALL_TOOL_NAMES) => "read")
(check-true (not (not (member "bash" PI_ALL_TOOL_NAMES))))

(check-report)
