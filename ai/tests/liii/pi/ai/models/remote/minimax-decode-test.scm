;; %minimax-decode
;; 读取 MiniMax 模型标识与显示名，为 M3.1 Flash 和 M4 声明本地思考能力。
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
  (liii pi ai thinking)
  (liii pi ai models remote minimax-cn)
) ;import
(check-set-mode! 'report-failed)

(define (invalid? text)
  (catch #t (lambda () (%minimax-decode text) #f) (lambda args #t))
) ;define

(define (check-effort m)
  (check (pi-model-thinking-levels m) => '("low" "medium" "high" "xhigh" "max"))
  (check (json-ref m "compat" "thinkingFormat") => "output_config.effort")
  (check (pi-model-thinking-target m "high") => "high")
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
  (check-effort m)
  (check (pi-model-thinking-levels m3) => '())
  (check-false (json-contains-key? m3 "compat"))
  ;; 规格与路由字段一律不来自远端
  (check-false (json-contains-key? m "created_at"))
  (check-false (json-contains-key? m "contextWindow"))
  (check-false (json-contains-key? m "api"))
  (check-false (json-contains-key? m "baseUrl"))
) ;let*

;; display_name 缺省或空白时回退 id；远端注入字段被丢弃
(let ((m (vector-ref (%minimax-decode "{\"data\":[{\"id\":\"MiniMax-M4\",\"display_name\":\"  \",\"type\":\"model\",\"api\":\"bad\",\"baseUrl\":\"bad\",\"compat\":{\"thinkingFormat\":\"bad\"},\"reasoning\":false,\"thinkingLevelMap\":{\"high\":\"bad\"}}]}"
                     ) ;%minimax-decode
           0
         ) ;vector-ref
      ) ;m
     ) ;
  (check (json-ref m "id") => "MiniMax-M4")
  (check (json-ref m "name") => "MiniMax-M4")
  (check-false (json-contains-key? m "api"))
  (check-false (json-contains-key? m "baseUrl"))
  (check-effort m)
) ;let

;; 空目录合法
(check (%minimax-decode "{\"data\":[],\"has_more\":false}") => #())

;; 非法行与未完成分页：data 必须为数组且存在；行内 type 必须为 model、id 非空
(check-true (invalid? "{\"data\":{}}"))
(check-true (invalid? "{\"object\":\"list\"}"))
(check-true (invalid? "{\"data\":[{\"id\":\"x\"}]}"))
(check-true (invalid? "{\"data\":[{\"type\":\"model\"}]}"))
(check-true (invalid? "{\"data\":[{\"id\":\"  \",\"type\":\"model\"}]}"))
(check-true (invalid? "{\"data\":[{\"id\":\"x\",\"type\":\"other\"}]}"))
(check-true (invalid? "{\"data\":[{\"id\":\"x\",\"type\":\"model\",\"display_name\":42}]}")
) ;check-true
(check-true (invalid? "{\"data\":[],\"has_more\":true}"))
(check-true (invalid? "{\"data\":[],\"next_cursor\":\"more\"}"))
(check-true (invalid? "not-json"))

(check-report)
