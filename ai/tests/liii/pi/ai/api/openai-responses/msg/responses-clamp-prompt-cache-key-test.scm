;; responses-clamp-prompt-cache-key
;; 最多保留前 64 个字符；#f 原样返回。
;;
;; 语法
;; ----
;; (responses-clamp-prompt-cache-key key)
;;
;; 参数
;; ----
;; key 是缓存键或 #f。
;;
;; 返回值
;; ----
;; 最多保留前 64 个字符；#f 原样返回。

(import (scheme base) (liii check) (liii pi ai api openai-responses msg))

(check-set-mode! 'report-failed)

(check (responses-clamp-prompt-cache-key #f) => #f)
(let ((prefix (make-string 64 #\a)))
  (check (responses-clamp-prompt-cache-key (string-append prefix "x")) => prefix)
) ;let

(check-report)
