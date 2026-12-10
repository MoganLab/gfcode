;; sh-guard-check-tool-call-with-policy
;; 用显式 policy 快照构造 tool_call 监听器（不重新读取三层配置）。
;;
;; 语法
;; ----
;; (sh-guard-check-tool-call-with-policy cwd policy)
;;
;; 参数
;; ----
;; cwd : string?
;; 工作区目录，用于解析 pathPrefix 与写目标路径。
;;
;; policy : sh-guard-policy?
;; 已加载的策略快照。
;;
;; 返回值
;; ----
;; procedure?
;; 接收 tool_call payload 的监听器：未受管工具返回 continue；bash / edit / write
;; 按给定 policy 返回 continue 或 (block reason)；policy 带配置错误时一律 block。

(set! *load-path*
  (append (list "." ".." "../.." "../../.." "../../../.." "../../../../..")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (liii json)
  (gfcode guard config)
  (gfcode guard tool-adapter)
  (gfcode guard types)
) ;import
(check-set-mode! 'report-failed)

(define readonly
  (sh-guard-parse-policy (string->json "{\"rules\":[{\"id\":\"block.edit.inside-workspace\",\"effect\":\"block\",\"tool\":\"edit\",\"pathPrefix\":\".\",\"reason\":\"禁止编辑当前工作区内的文件\"},{\"id\":\"block.write.inside-workspace\",\"effect\":\"block\",\"tool\":\"write\",\"pathPrefix\":\".\",\"reason\":\"禁止向当前工作区内的文件写入\"}]}"
                         ) ;string->json
  ) ;sh-guard-parse-policy
) ;define

(define listener (sh-guard-check-tool-call-with-policy "." readonly))

(check
  (listener '((tool . "edit") (input (path . "notes.txt"))))
  =>
  (list 'block "禁止编辑当前工作区内的文件")
) ;check
(check
  (listener '((tool . "write") (input (path . "sub/new.txt"))))
  =>
  (list 'block "禁止向当前工作区内的文件写入")
) ;check

;; 工作区外放行，未受管工具 continue。
(check
  (listener '((tool . "edit") (input (path . "../outside.txt"))))
  =>
  'continue
) ;check
(check
  (listener '((tool . "read") (input (path . "README.md"))))
  =>
  'continue
) ;check
(check
  (listener '((tool . "bash") (input (command . "echo hi"))))
  =>
  'continue
) ;check

;; 拿不到 path 时 fail-closed。
(check
  (car
    (listener '((tool . "edit") (input (content . "x"))))
  ) ;car
  =>
  'block
) ;check

;; policy 带配置错误时一律 block。
(check
  (car
   ((sh-guard-check-tool-call-with-policy "." (make-sh-guard-policy '() "broken"))
    '((tool . "bash") (input (command . "echo hi")))
   ) ;
  ) ;car
  =>
  'block
) ;check

(check-report)
