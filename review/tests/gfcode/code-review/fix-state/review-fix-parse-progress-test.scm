;; review-fix-parse-progress
;; 从当前批次的一段可见助手正文中解析 Review Fix 进度标记。
;;
;; 语法
;; ----
;; (review-fix-parse-progress text)
;;
;; 参数
;; ----
;; text : string
;; 一段可见助手正文（非字符串抛 type-error）。
;;
;; 返回值
;; ----
;; list
;; review-fix-progress? 组成的列表，按文本中出现顺序排列。
;; 只识别 [FIX:正整数:START|FIXED|SKIPPED|FAILED]，动作须全大写；
;; 忽略未知编号（解析阶段不过滤编号，由状态应用阶段忽略）、非法格式、
;; [FIX-DONE:n]、[DONE:n]、小写动作、多余字段及自然语言。
;; 极大正整数在解析阶段保留为合法整数，应用阶段按未知编号忽略。

(import (scheme base) (liii check) (gfcode code-review fix-state))
(check-set-mode! 'report-failed)

(check (review-fix-parse-progress "") => '())
(check (review-fix-parse-progress "没有任何标记") => '())

(let ((ps (review-fix-parse-progress "[FIX:3:START] [FIX:3:FIXED] 然后 [FIX:5:SKIPPED]\n[FIX:7:FAILED]"
          ) ;review-fix-parse-progress
      ) ;ps
     ) ;
  (check (length ps) => 4)
  (check (map review-fix-progress-id ps) => '(3 3 5 7))
  (check (map review-fix-progress-action ps) => '(start fixed skipped failed))
) ;let

(check (length (review-fix-parse-progress "[FIX:3:FIXED][FIX:3:START][FIX:3:FIXED]"))
  =>
  3
) ;check

(for-each (lambda (s) (check (review-fix-parse-progress s) => '()))
  '("[FIX-DONE:3]" "[DONE:3]" "[FIX:0:FIXED]" "[FIX:-1:FIXED]" "[FIX:1.5:FIXED]"
    "[FIX:3:fixed]" "[FIX:3:Start]" "[FIX:3:DONE]" "[FIX:3:START:x]"
    "[FIX:3:FIXED" "[FIX:3]" "[FIX::FIXED]" "[FIX:abc:FIXED]" "[FIX: 3:FIXED]"
    "[FIX:3: FIXED]" "[fix:3:FIXED]" "[FIX:3:STARTED]" "[FIX:3:FAILED_S]"
    "全部完成" "Fixed #3")
) ;for-each

(let ((ps (review-fix-parse-progress "坏 [FIX:x:FIXED] 好 [FIX:4:FIXED] 坏 [FIX:0:FIXED] 再 [FIX:2:START]"
          ) ;review-fix-parse-progress
      ) ;ps
     ) ;
  (check (map review-fix-progress-id ps) => '(4 2))
) ;let

(check-catch 'type-error (review-fix-parse-progress #f))
(check-catch 'type-error (review-fix-parse-progress 3))

(check-report)
