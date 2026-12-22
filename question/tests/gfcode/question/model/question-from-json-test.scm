;; question-from-json
;; 从 JSON/alist 构造并校验题目记录。
;;
;; 语法
;; ----
;; (question-from-json obj index)
;;
;; 参数
;; ----
;; obj
;; :
;; alist
;; 原始题目对象。
;; index : integer?
;; 0 起始的题目序号，用于生成默认 label。
;;
;; 返回值
;; ----
;; question?
;; 规范化后的题目记录。

;; id/prompt
;; 非法、选项非向量、label
;; 与
;; allowOther
;; 组合导致无法作答时抛
;; misc-error；
;; label
;; 缺省或
;; null
;; 时回退为
;; Q
;; (index+1)
;; ；allowOther
;; 非布尔时回退
;; #t。

(set! *load-path* (append (list "." ".." "../question") *load-path*))

(import (scheme base) (liii check) (liii json) (gfcode question model))

(check-set-mode! 'report-failed)

(let* ((q (question-from-json (string->json "{\"id\":\"a\",\"prompt\":\"P\",\"options\":[{\"value\":\"x\",\"label\":\"X\"}],\"allowOther\":false}"
                              ) ;string->json
            1
          ) ;question-from-json
       ) ;q
       (q2 (question-from-json (string->json "{\"id\":\"b\",\"prompt\":\"P2\",\"label\":\"标签\",\"options\":[]}"
                               ) ;string->json
             2
           ) ;question-from-json
       ) ;q2
      ) ;
  (check (question-label q) => "Q2")
  (check-false (question-allow-other? q))
  (check (question-label q2) => "标签")
  (check-true (question-allow-other? q2))
) ;let*
(check-catch 'no-catch
  (question-from-json (string->json "{\"id\":\"x\",\"prompt\":\"?\",\"options\":[],\"allowOther\":false}"
                      ) ;string->json
    0
  ) ;question-from-json
) ;check-catch
(check-catch 'no-catch
  (question-from-json (string->json "{\"id\":\"x\",\"prompt\":\"?\",\"options\":\"bad\"}")
    0
  ) ;question-from-json
) ;check-catch
(check-catch 'no-catch
  (question-from-json (string->json "{\"prompt\":\"?\",\"options\":[]}") 0)
) ;check-catch

(check-report)
