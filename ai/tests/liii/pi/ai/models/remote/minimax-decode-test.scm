;; %minimax-decode
;; 读取 MiniMax 模型标识与显示名，规格字段由本地维护。
;;
;; 语法
;; ----
;; (%minimax-decode text)
;; 参数
;; ----
;; text 为 Anthropic 兼容模型列表的 JSON 响应字符串。
;; 返回值
;; ----
;; 返回完整模型向量；type 非 model、id 缺失或分页未完成时抛错。
;; 远端注入的 api/baseUrl/thinkingLevelMap 等字段不进入结果。
(import (scheme base)
  (liii check)
  (liii json)
  (liii pi ai models remote minimax-cn)
) ;import
(check-set-mode! 'report-failed)

(define (invalid? text)
  (catch #t (lambda () (%minimax-decode text) #f) (lambda args #t))
) ;define

;; 官方响应样例（platform.minimaxi.com Anthropic List Models）
(let* ((rows (%minimax-decode "{\"data\":[{\"id\":\"MiniMax-M3.1-Flash\",\"created_at\":\"2026-09-16T10:55:18Z\",\"display_name\":\"MiniMax-M3.1-Flash\",\"type\":\"model\"},{\"id\":\"MiniMax-M3\",\"display_name\":\"MiniMax M3\",\"type\":\"model\"}],\"first_id\":\"MiniMax-M3.1-Flash\",\"has_more\":false,\"last_id\":\"MiniMax-M3\"}"
               ) ;%minimax-decode
       ) ;rows
       (m (vector-ref rows 0))
       (m3 (vector-ref rows 1))
      ) ;
  (check (vector-length rows) => 2)
  (check (json-ref m "id") => "MiniMax-M3.1-Flash")
  (check (json-ref m "name") => "MiniMax-M3.1-Flash")
  (check (json-ref m3 "name") => "MiniMax M3")
  ;; 只保留身份字段：规格与路由字段一律不来自远端
  (check-false (json-contains-key? m "created_at"))
  (check-false (json-contains-key? m "contextWindow"))
  (check-false (json-contains-key? m "api"))
  (check-false (json-contains-key? m "baseUrl"))
) ;let*

;; display_name 缺省或空白时回退 id；远端注入字段被丢弃
(let ((m (vector-ref (%minimax-decode "{\"data\":[{\"id\":\"MiniMax-M4\",\"display_name\":\"  \",\"type\":\"model\",\"api\":\"bad\",\"baseUrl\":\"bad\",\"thinkingLevelMap\":{\"high\":\"bad\"}}]}"
                     ) ;%minimax-decode
           0
         ) ;vector-ref
      ) ;m
     ) ;
  (check (json-ref m "id") => "MiniMax-M4")
  (check (json-ref m "name") => "MiniMax-M4")
  (check-false (json-contains-key? m "api"))
  (check-false (json-contains-key? m "baseUrl"))
  (check-false (json-contains-key? m "thinkingLevelMap"))
) ;let

;; 空目录合法
(check (%minimax-decode "{\"data\":[],\"has_more\":false}") => #())

;; 非法行与未完成分页
(check-true (invalid? "{\"data\":{}}")) ; data 必须为数组
(check-true (invalid? "{\"object\":\"list\"}")) ; 缺 data
(check-true (invalid? "{\"data\":[{\"id\":\"x\"}]}")) ; 缺 type
(check-true (invalid? "{\"data\":[{\"type\":\"model\"}]}")) ; 缺 id
(check-true (invalid? "{\"data\":[{\"id\":\"  \",\"type\":\"model\"}]}"))
(check-true (invalid? "{\"data\":[{\"id\":\"x\",\"type\":\"other\"}]}"))
(check-true (invalid? "{\"data\":[{\"id\":\"x\",\"type\":\"model\",\"display_name\":42}]}")
) ;check-true
(check-true (invalid? "{\"data\":[],\"has_more\":true}"))
(check-true (invalid? "{\"data\":[],\"next_cursor\":\"more\"}"))
(check-true (invalid? "not-json"))

(check-report)