;; responses-build-tool-declarations-from-names
;; 返回已解析的工具声明，跳过未找到的名称。
;;
;; 语法
;; ----
;; (responses-build-tool-declarations-from-names names resolver)
;;
;; 参数
;; ----
;; names 为启用的工具名列表；resolver 返回工具定义或 #f。
;;
;; 返回值
;; ----
;; 返回已解析的工具声明，跳过未找到的名称。

(import (scheme base)
  (liii check)
  (liii pi ai api openai-responses request)
  (liii pi ai tools definition)
) ;import

(check-set-mode! 'report-failed)

(let ((decls
        (responses-build-tool-declarations-from-names '("unknown" "read")
          (lambda (name)
            (and (string=? name "read")
              (pi-tool-definition name "读取" '(("type" . "object")))
            ) ;and
          ) ;lambda
        ) ;responses-build-tool-declarations-from-names
      ) ;decls
     ) ;
  (check
    (map (lambda (decl) (cdr (assoc "name" decl))) decls)
    =>
    '("read")
  ) ;check
) ;let

(check-report)
