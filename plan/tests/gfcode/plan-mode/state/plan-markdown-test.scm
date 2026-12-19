;; plan-markdown
;; 读取规划态保存的完整计划 Markdown 全文。
;;
;; 语法
;; ----
;; (plan-markdown s)
;;
;; 参数
;; ----
;; s : plan-state 规划状态。
;;
;; 返回值
;; ----
;; string
;; 用户可见的完整计划全文；尚未生成计划时为空串。

(set! *load-path* (append '("../ai") *load-path*))
(import (scheme base) (liii check) (liii json) (gfcode plan-mode state))
(check-set-mode! 'report-failed)

(define tools '("read" "write"))

(define markdown
  "## 需求分析\n当前 /plan 退出会清空计划。\nPlan:\n1. 提取公共执行函数\n2. 增加手动入口"
) ;define

;; accept-plan 接收 markdown 后写入状态，todos 与全文一致

(define plan
  (accept-plan (toggle-plan initial-state tools)
    '("提取公共执行函数" "增加手动入口")
    markdown
  ) ;accept-plan
) ;define
(check (planning? plan) => #t)
(check (plan-markdown plan) => markdown)
(check (map car (todos plan))
  =>
  '("提取公共执行函数" "增加手动入口")
) ;check

;; markdown 缺省为空串，不影响旧调用方
(check (plan-markdown (accept-plan (toggle-plan initial-state tools) '("A")))
  =>
  ""
) ;check
(check (plan-markdown initial-state) => "")

;; start-execution 保留 markdown 全文，执行态可继续预览

(define exec (start-execution plan))
(check (executing? exec) => #t)
(check (plan-markdown exec) => markdown)

;; mark-progress 不丢失 markdown
(check (plan-markdown (mark-progress exec "[DONE:1]" #f)) => markdown)

;; snapshot 写入 planMarkdown，空串时不写入字段（兼容旧快照）
(check (json-ref-string (snapshot plan) "planMarkdown" "missing") => markdown)
(check (assoc "planMarkdown" (snapshot initial-state)) => #f)

;; restore-state 从带 planMarkdown 的快照恢复全文
(let* ((entry (list '("type" . "custom")
                '("customType" . "plan-mode")
                (cons "data" (snapshot plan))
              ) ;list
       ) ;entry
       (s (restore-state (list entry) tools #f))
      ) ;
  (check (planning? s) => #t)
  (check (plan-markdown s) => markdown)
) ;let*

;; 旧会话快照缺少 planMarkdown 字段时退回空串
(let ((s (restore-state (list (string->json "{\"type\":\"custom\",\"customType\":\"plan-mode\",\"data\":{\"enabled\":true,\"todos\":[{\"step\":1,\"text\":\"A\",\"completed\":false}]}}"
                              ) ;string->json
                        ) ;list
           tools
           #f
         ) ;restore-state
      ) ;s
     ) ;
  (check (planning? s) => #t)
  (check (plan-markdown s) => "")
  (check (map car (todos s)) => '("A"))
) ;let

;; planMarkdown 非字符串（脏数据）时退回空串
(let ((s (restore-state (list (string->json "{\"type\":\"custom\",\"customType\":\"plan-mode\",\"data\":{\"enabled\":true,\"planMarkdown\":13,\"todos\":[]}}"
                              ) ;string->json
                        ) ;list
           tools
           #f
         ) ;restore-state
      ) ;s
     ) ;
  (check (plan-markdown s) => "")
) ;let

(check-report)
