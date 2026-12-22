;; todo-full-lines
;; 把待办记录列表渲染为完整清单行，保留全部条目与详情，不折叠数量。
;;
;; 语法
;; ----
;; (todo-full-lines items width)
;;
;; 参数
;; ----
;; items : (list todo-item?)
;; 待办记录列表，顺序即展示顺序。
;;
;; width : 正整数
;; 终端可用显示列宽，长标题和详情按该宽度折行，不截断详情。
;;
;; 返回值
;; ----
;; (list string ...)
;; 渲染后的展示行列表。每个待办至少一行标题，有 description 时追加缩进详情。
;; 不产生折叠提示，不限制条目数量。空列表或非正宽度时返回空列表。

(import (scheme base)
  (liii check)
  (liii list)
  (liii string)
  (liii tui text-width)
  (gfcode view todo)
  (gfcode view todo-item)
  (gfcode view theme)
) ;import
(check-set-mode! 'report-failed)

(define (strip s)
  (strip-ansi s)
) ;define

(define (every-line<=? lines width)
  (every
    (lambda (l) (<= (display-width (strip l)) width))
    lines
  ) ;every
) ;define

(define review-items
  (list (make-todo-item 1
          "修复会话恢复"
          'done
          "Critical"
          "session.scm:128"
          "完整描述1"
        ) ;make-todo-item
    (make-todo-item 3
      "处理异常退出"
      'in-progress
      "High"
      "worker.scm:246"
      "完整描述3"
    ) ;make-todo-item
    (make-todo-item 5 "修复布局" 'pending "High" "render.scm:86" #f)
    (make-todo-item 7 "跳过的项" 'skipped #f #f #f)
  ) ;list
) ;define

;; 完整清单保留全部条目顺序
(let ((lines (todo-full-lines review-items 80)))
  (check-true (>= (length lines) 4))
  (check-true
    (any (lambda (l) (string-contains? (strip l) "#1")) lines)
  ) ;check-true
  (check-true
    (any (lambda (l) (string-contains? (strip l) "#3")) lines)
  ) ;check-true
  (check-true
    (any (lambda (l) (string-contains? (strip l) "#5")) lines)
  ) ;check-true
) ;let

;; 有 description 的条目追加缩进详情行
(let ((lines (todo-full-lines review-items 80)))
  (check-true
    (any (lambda (l) (string-contains? (strip l) "完整描述1")) lines)
  ) ;check-true
  (check-true
    (any (lambda (l) (string-contains? (strip l) "完整描述3")) lines)
  ) ;check-true
) ;let

;; 无 description 的条目不产生额外详情行
(let ((lines (todo-full-lines (list (make-todo-item 1 "A" 'pending) (make-todo-item 2 "B" 'pending #f #f #f))
               80
             ) ;todo-full-lines
      ) ;lines
     ) ;
  (check (length lines) => 2)
) ;let

;; 六种状态全部保留
(let ((lines (todo-full-lines (list (make-todo-item 1 "A" 'pending)
                                (make-todo-item 2 "B" 'in-progress)
                                (make-todo-item 3 "C" 'done)
                                (make-todo-item 4 "D" 'skipped)
                                (make-todo-item 5 "E" 'failed)
                                (make-todo-item 6 "F" 'unconfirmed)
                              ) ;list
               80
             ) ;todo-full-lines
      ) ;lines
     ) ;
  (check-true (string-contains? (strip (list-ref lines 0)) "☐"))
  (check-true (string-contains? (strip (list-ref lines 1)) "▶"))
  (check-true (string-contains? (strip (list-ref lines 2)) "☑"))
  (check-true (string-contains? (strip (list-ref lines 3)) "−"))
  (check-true (string-contains? (strip (list-ref lines 4)) "✗"))
  (check-true (string-contains? (strip (list-ref lines 5)) "?"))
) ;let

;; 长标题和长详情按宽度折行，不截断详情
(let ((lines
        (todo-full-lines (list (make-todo-item 1 (make-string 50 #\中) 'pending #f #f (make-string 50 #\长))
                         ) ;list
          40
        ) ;todo-full-lines
      ) ;lines
     ) ;
  (check-true (every-line<=? lines 40))
  (check-true
    (any (lambda (l) (string-contains? (strip l) "长")) lines)
  ) ;check-true
) ;let

;; 长中文标题在完整清单中折行保留全部文字，而不是截断
(let* ((long-title (make-string 60 #\标))
       (lines (todo-full-lines (list (make-todo-item 3 long-title 'pending "High" "worker.scm:246" #f))
                30
              ) ;todo-full-lines
       ) ;lines
       (plain (map strip lines))
      ) ;
  (check-true (> (length lines) 1))
  (check-true (every-line<=? lines 30))
  ;; 第 2 行起全为标题折行内容（前缀在第 1 行已完整展示）
  (check (display-width (string-join (cdr plain) "")) => 130)
) ;let*

;; 30 项全部保留，不折叠
(let ((thirty (map (lambda (n) (make-todo-item n "项" 'pending)) (iota 30 1))))
  (let ((lines (todo-full-lines thirty 80)))
    (check (length lines) => 30)
    (check-true (string-contains? (strip (list-ref lines 29)) "#30"))
  ) ;let
) ;let

;; 原始非连续编号保留
(let ((lines (todo-full-lines (list (make-todo-item 1 "A" 'pending)
                                (make-todo-item 10 "B" 'pending)
                                (make-todo-item 3 "C" 'pending)
                              ) ;list
               80
             ) ;todo-full-lines
      ) ;lines
     ) ;
  (check-true (string-contains? (strip (list-ref lines 0)) "#1"))
  (check-true (string-contains? (strip (list-ref lines 1)) "#10"))
  (check-true (string-contains? (strip (list-ref lines 2)) "#3"))
) ;let

;; 空列表与非正宽度
(check (todo-full-lines '() 80) => '())
(check (todo-full-lines review-items 0) => '())

;; 重复渲染一致，不修改输入
(let ((items (list (make-todo-item 1 "A" 'pending "H" "f" "d"))))
  (let ((first (todo-full-lines items 80)) (second (todo-full-lines items 80)))
    (check first => second)
    (check (todo-item-title (car items)) => "A")
    (check (todo-item-description (car items)) => "d")
  ) ;let
) ;let

(check-report)
