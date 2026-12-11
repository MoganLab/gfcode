;; completion-edit-plan
;; 根据候选构造单行编辑。
;;
;; 语法
;; ----
;; (completion-edit-plan lines row col context value directory?)
;;
;; 参数
;; ----
;; lines : list? 逻辑行。
;; row : integer? 行号。
;; col : integer? 码点列。
;; context : list? 补全上下文。
;; value : string? 候选值，不含补全添加的引号或 @。
;; directory? : boolean? 是否为目录。
;;
;; 返回值
;; ----
;; list? 行号、起点、排他终点、替换文本、光标相对偏移。

(import (scheme base)
  (liii check)
  (gfcode app interactive completion-context)
  (gfcode app interactive completion-edit)
) ;import
(check-set-mode! 'report-failed)

(define (plan line col reason value dir?)
  (let ((ctx (completion-context (list line) 0 col reason)))
    (completion-edit-plan (list line) 0 col ctx value dir?)
  ) ;let
) ;define
(check (plan "请 @\"设\"右侧" 5 'natural "设计 文档" #t)
  =>
  '(0 2 6 "@\"设计 文档/\"" 8)
) ;check
(check (plan "@设后" 2 'natural "设计 文档" #f)
  =>
  '(0 0 2 "@\"设计 文档\" " 9)
) ;check
(check (plan "看 src/ma后" 8 'tab "src/main" #f) => '(0 2 8 "src/main" 8))
(check (plan "/mo" 3 'tab "model" #f) => '(0 0 3 "/model " 7))

(check-report)
