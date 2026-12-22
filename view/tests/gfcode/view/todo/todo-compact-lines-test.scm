;; todo-compact-lines
;; 把待办记录列表渲染为紧凑清单行，每项一行，长列表折叠并给出剩余项提示。
;;
;; 语法
;; ----
;; (todo-compact-lines items width [max-lines])
;;
;; 参数
;; ----
;; items : (list todo-item?)
;; 待办记录列表，顺序即展示顺序，不重新编号或排序。
;;
;; width : 正整数
;; 终端可用显示列宽，输出每个逻辑行不超过该宽度。
;;
;; max-lines : 正整数，可选，默认 6
;; 包含折叠提示在内的总行数预算，默认 6 对应最多 5 个待办加 1 行提示。
;;
;; 返回值
;; ----
;; (list string ...)
;; 渲染后的展示行列表。空列表、非正宽度或非正高度时返回空列表。
;; 折叠窗口围绕首个进行中项居中；无进行中项时以首个待处理项定位。
;; 每行 display-width 不超过 width；不强行补齐到 width。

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
    (make-todo-item 9 "失败的项" 'failed "Medium" "f.scm" "x")
    (make-todo-item 11 "未确认项" 'unconfirmed #f #f #f)
    (make-todo-item 13 "第13项" 'pending #f #f #f)
  ) ;list
) ;define

;; 默认上限 6 行：5 个待办 + 1 行折叠提示
(let ((lines (todo-compact-lines review-items 80)))
  (check (length lines) => 6)
  (check-true (every-line<=? lines 80))
  (check-true (string-contains? (strip (list-ref lines 1)) "#3"))
  (check-true (string-contains? (strip (list-ref lines 5)) "还有 2 项"))
) ;let

;; 5 项及以下不折叠，不产生提示行
(let ((lines (todo-compact-lines (take review-items 5) 80)))
  (check (length lines) => 5)
  (check-false
    (any (lambda (l) (string-contains? (strip l) "还有")) lines)
  ) ;check-false
) ;let

;; 6 项折叠为 5 项 + 提示，剩余 1 项
(let ((six (append (take review-items 5) (list (make-todo-item 14 "第14项" 'pending)))
      ) ;six
     ) ;
  (let ((lines (todo-compact-lines six 80)))
    (check (length lines) => 6)
    (check-true (string-contains? (strip (list-ref lines 5)) "还有 1 项"))
  ) ;let
) ;let

;; 六种状态符号（不折叠以便全部可见）
(let ((lines (todo-compact-lines (list (make-todo-item 1 "A" 'pending)
                                   (make-todo-item 2 "B" 'in-progress)
                                   (make-todo-item 3 "C" 'done)
                                   (make-todo-item 4 "D" 'skipped)
                                   (make-todo-item 5 "E" 'failed)
                                   (make-todo-item 6 "F" 'unconfirmed)
                                 ) ;list
               80
               7
             ) ;todo-compact-lines
      ) ;lines
     ) ;
  (check (length lines) => 6)
  (check-true (string-contains? (strip (list-ref lines 0)) "☐"))
  (check-true (string-contains? (strip (list-ref lines 1)) "▶"))
  (check-true (string-contains? (strip (list-ref lines 2)) "☑"))
  (check-true (string-contains? (strip (list-ref lines 3)) "−"))
  (check-true (string-contains? (strip (list-ref lines 4)) "✗"))
  (check-true (string-contains? (strip (list-ref lines 5)) "?"))
) ;let

;; 完成项使用绿色 + 删除线，进行中项使用强调色
(let ((lines (todo-compact-lines (list (make-todo-item 1 "A" 'done) (make-todo-item 2 "B" 'in-progress))
               80
             ) ;todo-compact-lines
      ) ;lines
     ) ;
  (check-true (string-contains? (list-ref lines 0) %fg-added))
  (check-true (string-contains? (list-ref lines 0) "\x1b;[9m"))
  (check-true (string-contains? (list-ref lines 0) %ansi-reset))
  (check-true (string-contains? (list-ref lines 1) %fg-accent))
) ;let

;; 原始非连续编号原样保留
(let ((lines (todo-compact-lines (list (make-todo-item 1 "A" 'pending)
                                   (make-todo-item 10 "B" 'pending)
                                   (make-todo-item 3 "C" 'pending)
                                 ) ;list
               80
             ) ;todo-compact-lines
      ) ;lines
     ) ;
  (check-true (string-contains? (strip (list-ref lines 0)) "#1"))
  (check-true (string-contains? (strip (list-ref lines 1)) "#10"))
  (check-true (string-contains? (strip (list-ref lines 2)) "#3"))
) ;let

;; 无元数据的 Plan 项：不补严重程度/位置标签
(let ((lines (todo-compact-lines (list (make-todo-item 1 "A" 'pending) (make-todo-item 2 "B" 'done))
               60
             ) ;todo-compact-lines
      ) ;lines
     ) ;
  (check (length lines) => 2)
  (check-false (string-contains? (strip (car lines)) "High"))
) ;let

;; 当前项位于末尾时仍可见
(let ((lines
        (todo-compact-lines
          (append (map (lambda (n) (make-todo-item n "项" 'pending)) (iota 6 1))
            (list (make-todo-item 99 "当前项" 'in-progress))
          ) ;append
          80
          6
        ) ;todo-compact-lines
      ) ;lines
     ) ;
  (check-true
    (any (lambda (l) (string-contains? (strip l) "#99")) lines)
  ) ;check-true
) ;let

;; 高度为 1 且需要折叠时保留定位到的待办，不单独显示提示
(let ((lines (todo-compact-lines review-items 80 1)))
  (check (length lines) => 1)
  (check-true (string-contains? (strip (car lines)) "#3"))
) ;let

;; 高度为 2：保留 1 个待办 + 1 行提示
(let ((lines (todo-compact-lines review-items 80 2)))
  (check (length lines) => 2)
  (check-true (string-contains? (strip (cadr lines)) "还有"))
) ;let

;; 高度大于列表长度时展示全部，不补提示
(let ((lines (todo-compact-lines (take review-items 3) 80 10)))
  (check (length lines) => 3)
  (check-false
    (any (lambda (l) (string-contains? (strip l) "还有")) lines)
  ) ;check-false
) ;let

;; 长中文标题在窄终端不溢出
(let ((lines
        (todo-compact-lines (list (make-todo-item 1 (make-string 50 #\中) 'pending))
          40
        ) ;todo-compact-lines
      ) ;lines
     ) ;
  (check-true (every-line<=? lines 40))
) ;let

;; 极窄终端 1~5 列不溢出
(let ((lines (todo-compact-lines (take review-items 3) 1)))
  (check-true (every-line<=? lines 1))
) ;let
(let ((lines (todo-compact-lines (take review-items 3) 5)))
  (check-true (every-line<=? lines 5))
) ;let

;; 零尺寸与空列表
(check (todo-compact-lines '() 80) => '())
(check (todo-compact-lines review-items 0) => '())
(check (todo-compact-lines review-items 80 0) => '())

;; 30 项折叠数量正确
(let ((thirty (map (lambda (n) (make-todo-item n "项" 'pending)) (iota 30 1))))
  (let ((lines (todo-compact-lines thirty 80)))
    (check (length lines) => 6)
    (check-true (string-contains? (strip (list-ref lines 5)) "还有 25 项"))
  ) ;let
) ;let

;; 渲染结果在重复调用时一致，不修改输入
(let ((items (list (make-todo-item 1 "A" 'pending) (make-todo-item 2 "B" 'done))))
  (let ((first (todo-compact-lines items 80)) (second (todo-compact-lines items 80)))
    (check first => second)
    (check (todo-item-title (car items)) => "A")
    (check (todo-item-status (cadr items)) => 'done)
  ) ;let
) ;let

(check-report)
