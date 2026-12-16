;; responses-map-usage
;; 将 Responses usage 对象映射为标准 usage alist。
;;
;; 语法
;; ----
;; (responses-map-usage usage-meta)
;;
;; 参数
;; ----
;; usage-meta : alist。input_tokens / output_tokens 顶层，details 取子字段。
;;
;; 返回值
;; ----
;; input 排除 cacheRead 和 cacheWrite，最低为零。reasoning 已包含在 output 中。
;; totalTokens 优先使用 total_tokens，缺失时按原始输入加输出计算。

(import (liii check) (liii pi ai api openai-responses))

(check-set-mode! 'report-failed)

(let ((usage
        (responses-map-usage '(("input_tokens" . 12)
                               ("output_tokens" . 7)
                               ("input_tokens_details" ("cached_tokens" . 4))
                               ("output_tokens_details"
                                ("reasoning_tokens" . 3)))
        ) ;responses-map-usage
      ) ;usage
     ) ;
  (check (cdr (assoc 'input usage)) => 8)
  (check (cdr (assoc 'cacheWrite usage)) => 0)
  (check (cdr (assoc 'output usage)) => 7)
  (check (cdr (assoc 'cacheRead usage)) => 4)
  (check (cdr (assoc 'reasoning usage)) => 3)
  (check (cdr (assoc 'totalTokens usage)) => 19)
) ;let

;; 同一请求的缓存读取与写入互不重叠，兼容符号键。
(let ((usage
        (responses-map-usage '((input_tokens . 10000)
                               (input_tokens_details (cached_tokens . 9000)
                                 (cache_write_tokens . 300))
                               (output_tokens . 50))
        ) ;responses-map-usage
      ) ;usage
     ) ;
  (check (cdr (assoc 'input usage)) => 700)
  (check (cdr (assoc 'cacheRead usage)) => 9000)
  (check (cdr (assoc 'cacheWrite usage)) => 300)
  (check (cdr (assoc 'totalTokens usage)) => 10050)
) ;let

;; 缺少 details 时为普通输入。即使缺少输出分项也保留服务端总量。
(let ((usage (responses-map-usage '((input_tokens . 12) (total_tokens . 19)))))
  (check (cdr (assoc 'input usage)) => 12)
  (check (cdr (assoc 'cacheRead usage)) => 0)
  (check (cdr (assoc 'cacheWrite usage)) => 0)
  (check (cdr (assoc 'totalTokens usage)) => 19)
) ;let

;; 兼容端点的缓存分项超出输入时，不能产生负数输入。
(let ((usage
        (responses-map-usage '((input_tokens . 8)
                               (input_tokens_details (cached_tokens . 8)
                                 (cache_write_tokens . 1)))
        ) ;responses-map-usage
      ) ;usage
     ) ;
  (check (cdr (assoc 'input usage)) => 0)
) ;let

(check-report)
