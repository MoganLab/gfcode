;; pi-byte-length
;; 计算字符串的原始字节长度，用于工具输出截断配额。
;; 含非法 UTF-8 字节的字符串（GBK 输出、二进制、被截断的多字节序列）
;; 按字节数统计，不抛错；合法字符串的字节数与 UTF-8 编码一致。
;;
;; 语法
;; ----
;; (pi-byte-length ...)
;;
;; 参数
;; ----
;; 见各断言场景：本测试按用例组织，覆盖典型入参。
;;
;; 返回值
;; ------
;; 见各断言场景：按被测函数实际返回值断言。

(import (scheme base) (liii check) (liii pi code core tools truncate))

(check-set-mode! 'report-failed)

;; pi-byte-length
;; 计算字符串的原始字节长度。
(check (pi-byte-length "hello") => 5)
(check (pi-byte-length "金鱼") => 6)
(check (pi-byte-length "") => 0)

;; 非法 UTF-8 字节：按字节数统计，不抛 value-error。
(check (pi-byte-length (byte-vector->string (bytevector 104 105 255 254 33)))
  =>
  5
) ;check
;; 被截断的多字节序列（“金”的首字节）。
(check (pi-byte-length (byte-vector->string (bytevector 233))) => 1)

(check-report)
